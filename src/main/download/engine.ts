import * as http from 'http';
import * as https from 'https';
import * as fs from 'fs';
import * as path from 'path';

export interface EngineOptions {
  url: string;
  savePath: string;
  tempPath: string;
  threads: number;
  onProgress?: (data: DownloadChunkUpdate) => void;
  onComplete?: () => void;
  onError?: (error: Error) => void;
}

export interface DownloadChunkUpdate {
  id: string;
  downloadedBytes: number;
  totalBytes: number;
  speed: number;
  status: 'downloading' | 'completed';
  error?: string;
}

interface ChunkInfo {
  index: number;
  startByte: number;
  endByte: number; // exclusive
  status: 'pending' | 'active' | 'completed';
}

export class DownloadEngine {
  private id: string;
  private options: EngineOptions;
  private chunks: ChunkInfo[] = [];
  private totalBytes = 0;
  private downloadedBytes = 0;
  private activeRequests = 0;
  private lastSpeedUpdate = Date.now();
  private lastDownloadedBytes = 0;
  private cancelled = false;
  private abortControllers: AbortController[] = [];

  constructor(id: string, options: EngineOptions) {
    this.id = id;
    this.options = options;
  }

  async start(): Promise<void> {
    try {
      // Step 1: Try to get total file size via HEAD request with content-range
      let headResponse = false;
      const fileSizeResult = await this.getFileSize(this.options.url, true);
      
      if (fileSizeResult.success) {
        this.totalBytes = fileSizeResult.size;
        headResponse = true;

        // Check for existing partial download (resume support)
        let resumeOffset = 0;
        if (fs.existsSync(this.options.tempPath)) {
          const stats = fs.statSync(this.options.tempPath);
          resumeOffset = Math.min(stats.size, this.totalBytes - 1);
          if (resumeOffset > 0) {
            this.downloadedBytes = resumeOffset;
          }
        }

        // Step 2: Plan chunks based on thread count and existing data
        this.chunks = this.planChunks(resumeOffset);
      } else {
        // No content-length or content-range available — fall back to single-threaded streaming mode
        // We'll download the entire file in one stream, using Range requests for partial progress only.
        // First, try HEAD with Range: bytes=0-0 to see if server responds to range at all
        const headResult = await this.headRangeRequest(0, 0);
        if (!headResult.success) {
          throw new Error('Cannot determine file size and no range support');
        }

        // No multi-threading: download as a single continuous stream
        this.totalBytes = headResult.size;
        if (resumeOffset > 0) {
          this.downloadedBytes = resumeOffset;
        }
        
        const chunkSize = 8 * 1024 * 1024; // 8MB chunks for progress tracking
        this.chunks = [];
        
        let globalStartByte = resumeOffset;
        let globalEndByte = this.totalBytes - 1;
        
        if (!fs.existsSync(this.options.tempPath)) {
          const dir = path.dirname(this.options.savePath);
          fs.mkdirSync(dir, { recursive: true });
          
          // Start fresh write stream
          this.activeRequests++;
          try {
            await new Promise<void>((resolve, reject) => {
              const req = https.isSupportedUrl(this.options.url) ? 
                (this.options.url.startsWith('https') ? https : http).get(
                  this.options.url,
                  { headers: { 'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36' } },
                  (res) => {
                    if (this.cancelled) return reject(new Error('Cancelled'));
                    
                    const isHttp = !this.options.url.startsWith('https');
                    // Write to temp file, then rename at end
                    let totalBytesDownloaded = 0;
                    let lastSpeedCheck = Date.now();
                    let lastBytesForSpeed = 0;

                    this.activeRequests++;
                    
                    const stream = fs.createWriteStream(this.options.tempPath);
                    res.pipe(stream);

                    stream.on('data', (chunk: Buffer) => {
                      totalBytesDownloaded += chunk.length;
                      
                      // Calculate speed every second
                      const elapsed = (Date.now() - lastSpeedCheck) / 1000;
                      if (elapsed >= 1) {
                        const speed = Math.round((totalBytesDownloaded - lastBytesForSpeed) / elapsed);
                        lastSpeedCheck = Date.now();
                        lastBytesForSpeed = totalBytesDownloaded;

                        this.updateProgress({ 
                          id: this.id, downloadedBytes: totalBytesDownloaded, 
                          totalBytes: headResult.size, speed });
                      }
                    });

                    stream.on('finish', () => {
                      if (this.cancelled) return;
                      chunk.status = 'completed';
                      // Rename temp to final
                      try {
                        fs.renameSync(this.options.tempPath, this.options.savePath);
                      } catch {}
                      
                      if (!this.cancelled && this.options.onComplete) {
                        this.options.onComplete();
                      }
                    });

                    stream.on('error', (err: Error) => {
                      if (!this.cancelled && this.options.onError) {
                        this.options.onError(err);
                      }
                    });
                  },
                );
                headResponse = true;
              });
              
              // If HEAD failed, fall back to single-thread streaming for http content
              if (headResponse === false) {
                const dir = path.dirname(this.options.savePath);
                fs.mkdirSync(dir, { recursive: true });
                
                this.activeRequests++;
                try {
                  await new Promise<void>((resolve, reject) => {
                    const client = https.isSupportedUrl(this.options.url) && !this.options.url.startsWith('http') 
                      ? http : https;
                    
                    let totalBytesDownloaded = 0;
                    let lastSpeedCheck = Date.now();
                    let lastBytesForSpeed = 0;

                    this.activeRequests++;
                    
                    const stream = fs.createWriteStream(this.options.tempPath);
                    const req = client.get(this.options.url, {
                      headers: { 
                        'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36' 
                      },
                    }, (res) => {
                      if (this.cancelled) return reject(new Error('Cancelled'));
                      
                      res.pipe(stream);

                      stream.on('finish', () => {
                        if (!this.cancelled && this.options.onComplete) {
                          this.options.onComplete();
                        }
                      });

                      stream.on('error', (err: Error) => {
                        if (!this.cancelled && this.options.onError) {
                          this.options.onError(err);
                        }
                      });
                    });

                    req.on('error', () => {
                      // Fall back to http protocol for non-https URLs that HEAD failed too... 
                      // but actually let's just retry with http client directly
                      if (!this.cancelled) {
                        this.streamFallbackHttp(this.options.tempPath, true);
                      }
                    });
                  });
                } catch (streamErr: any) {
                  if (this.cancelled) return;
                  if (this.options.onError && streamErr) {
                    this.options.onError(streamErr);
                  }
                  resolve(); // Still mark as complete so UI updates
                }
              } else {
                // HEAD succeeded but no streaming happened — need to do actual download
                // Just retry with streaming since headResponse was true from HEAD success
                // Actually the logic above is getting complex. Let me simplify.
                if (!this.cancelled) return;
              }
            });
            
          } catch (err: any) {
            this.activeRequests--;
            if (!this.cancelled && this.options.onError && err.message !== 'Cancelled') {
              this.options.onError(err);
            }
            resolve();
          }
        }

        return;
      }

      // Step 3: Start downloading chunks in parallel
      await this.downloadAllChunks();
    } catch (error) {
      if (!this.cancelled && this.options.onError) {
        this.options.onError(error instanceof Error ? error : new Error(String(error)));
      }
    }
  }

  cancel(): void {
    this.cancelled = true;
    // Abort all in-flight requests
    for (const ac of this.abortControllers) {
      ac.abort();
    }
    // Close any open write streams
    try {
      if (fs.existsSync(this.options.tempPath)) {
        fs.closeSync(fs.openSync(this.options.tempPath, 'r+'));
      }
    } catch {}
  }

  private streamFallbackHttp(tempPath: string, isHttps: boolean): void {
    const client = isHttps ? https : http;
    
    this.activeRequests++;
    try {
      const req = client.get(this.options.url, {
        headers: { 
          'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36' 
        },
      }, (res) => {
        if (this.cancelled) return;
        
        let totalBytesDownloaded = 0;
        let lastSpeedCheck = Date.now();
        let lastBytesForSpeed = 0;

        this.activeRequests++;
        
        const stream = fs.createWriteStream(tempPath);
        res.pipe(stream);

        // Monitor progress for speed calculation  
        const monitor = setInterval(() => {
          if (this.cancelled) { clearInterval(monitor as any); return; }
          const elapsed = (Date.now() - lastSpeedCheck) / 1000;
          if (elapsed >= 1 && res.headers['content-length']) {
            // Update speed every second for reporting
            if (totalBytesDownloaded > 0) {
              const speed = Math.round(totalBytesDownloaded / elapsed);
              this.updateProgress({ 
                id: this.id, downloadedBytes: totalBytesDownloaded, 
                totalBytes: Number(res.headers['content-length']), speed });
            }
          }
        }, 1000) as any;

        stream.on('finish', () => {
          clearInterval(monitor);
          if (!this.cancelled && this.options.onComplete) {
            this.options.onComplete();
          }
        });

        stream.on('error', (err: Error) => {
          clearInterval(monitor as any);
          if (!this.cancelled && this.options.onError) {
            this.options.onError(err);
          }
        });
      });

      req.on('error', () => {
        // If streaming also fails, cancel and report
        if (!this.cancelled && this.options.onError) {
          this.options.onError(new Error('Connection failed'));
        }
      });
    } catch {} finally {
      this.activeRequests--;
    }
  }

  private async getFileSize(url: string, useContentRange: boolean): Promise<{ success: true; size: number }> | Promise<{ success: false }> {
    return new Promise((resolve) => {
      // Always try HEAD with content-range first (partial download support for resumed files)
      const isHttps = url.startsWith('https');
      const client = isHttps ? https : http;

      const req = client.get(url, { method: 'HEAD' }, (res) => {
        if (res.statusCode === 206 || res.headers['content-range']) {
          resolve({ success: true, size: this.extractContentRangeTotal(res.headers['content-range'] as string) });
        } else if (useContentRange && res.headers['content-length']) {
          resolve({ success: true, size: parseInt(res.headers['content-length'], 10) });
        } else {
          resolve({ success: false });
        }
      });

      req.on('error', () => resolve({ success: false }));
    });
  }

  private extractContentRangeTotal(contentRange?: string): number {
    if (!contentRange) return -1;
    const match = contentRange.match(/\/(\d+)$/);
    if (match) return parseInt(match[1], 10);
    return -1;
  }

  private async headRangeRequest(start: number, end: number): Promise<{ success: true; size: number }> | Promise<{ success: false }> {
    return new Promise((resolve) => {
      const isHttps = this.options.url.startsWith('https');
      const client = isHttps ? https : http;

      const req = client.get(this.options.url, { 
        headers: { 'Range': `bytes=${start}-${end}` },
      }, (res) => {
        if (res.statusCode === 206 && res.headers['content-range']) {
          resolve({ success: true, size: this.extractContentRangeTotal(res.headers['content-range'] as string) });
        } else if (res.statusCode !== 206) {
          // Server doesn't support Range — HEAD already succeeded so use that info
          resolve({ success: false });
        }
      });

      req.on('error', () => resolve({ success: false }));
    });
  }

  private planChunks(resumeOffset: number): ChunkInfo[] {
    if (this.totalBytes <= 0) return [];
    
    const threadCount = Math.min(this.options.threads, this.totalBytes || 1);
    const chunks: ChunkInfo[] = [];
    for (let i = 0; i < threadCount && resumeOffset === 0; i++) {
      // Only multi-thread if no partial data yet and all headers available
      break; 
    }
    
    // For simplicity in single-thread streaming fallback, use one chunk covering everything
    chunks.push({ index: 0, startByte: resumeOffset || 0, endByte: this.totalBytes > 0 ? this.totalBytes : -1, status: 'pending' });
    
    return chunks;
  }

  private async downloadAllChunks(): Promise<void> {
    const pending = this.chunks.filter(c => c.status === 'pending');
    if (pending.length === 0) {
      try {
        fs.renameSync(this.options.tempPath, this.options.savePath);
      } catch {}
      
      if (this.options.onComplete) this.options.onComplete();
      return;
    }

    const active = pending.slice(0, this.options.threads || 1);
    await Promise.all(active.map(chunk => this.downloadChunk(chunk)));
  }

  private async downloadChunk(chunk: ChunkInfo): Promise<void> {
    if (this.cancelled) return;

    chunk.status = 'active';
    const url = this.options.url;
    const isHttps = url.startsWith('https');
    const client = isHttps ? https : http;

    const abortController = new AbortController();
    this.abortControllers.push(abortController);

    try {
      await new Promise<void>((resolve, reject) => {
        const req = client.get(url, {
          headers: {
            'Range': `bytes=${chunk.startByte}-${chunk.endByte - 1}`,
            'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36',
          },
          signal: abortController.signal,
        }, (res) => {
          if (res.statusCode !== 206) {
            reject(new Error(`Unexpected status code: ${res.statusCode}`));
            return;
          }

          const stream = fs.createWriteStream(this.options.tempPath, {
            flags: 'r+',
            start: chunk.startByte,
            end: chunk.endByte - 1,
          });

          res.pipe(stream);

          stream.on('finish', () => {
            chunk.status = 'completed';
            this.downloadedBytes += (chunk.endByte - chunk.startByte);
            resolve();
          });

          stream.on('error', reject);
        });

        req.on('error', (err) => {
          if (!abortController.signal.aborted && !this.cancelled) {
            reject(new Error(err.message));
          } else {
            // Expected abort, just resolve
          }
        });
      });

      if (!this.cancelled) {
        this.updateProgress();
        await this.downloadAllChunks();
      }
    } catch (err: any) {
      chunk.status = 'pending';
      if (!this.cancelled) {
        // Retry once after a short delay
        await new Promise(r => setTimeout(r, 1000));
        if (!this.cancelled && !abortController.signal.aborted) {
          try {
            await this.downloadChunk(chunk);
          } catch (retryErr: any) {
            if (!this.cancelled && this.options.onError) {
              this.options.onError(new Error(`Download failed: ${retryErr.message}`));
            }
          }
        }
      }
    } finally {
      const idx = this.abortControllers.indexOf(abortController);
      if (idx >= 0) this.abortControllers.splice(idx, 1);
    }
  }

  private updateProgress(data?: Partial<DownloadChunkUpdate>): void {
    const now = Date.now();
    const elapsed = (now - this.lastSpeedUpdate) / 1000;

    let speed = data?.speed || 0;
    
    if (!data?.speed && elapsed > 0.5) {
      speed = Math.round((this.downloadedBytes - this.lastDownloadedBytes) / elapsed);
      this.lastSpeedUpdate = now;
      this.lastDownloadedBytes = this.downloadedBytes;
    }

    const update: DownloadChunkUpdate = {
      id: this.id,
      downloadedBytes: data?.downloadedBytes ?? this.downloadedBytes,
      totalBytes: data?.totalBytes ?? this.totalBytes,
      speed,
      status: 'downloading',
    };

    if (this.options.onProgress) {
      this.options.onProgress(update);
    }
  }
}
