import { useState } from 'react';

interface Props {
  onAdd: () => void;
  onSettings: () => void;
}

export default function Header({ onAdd, onSettings }: Props) {
  const [searchText, setSearchText] = useState('');

  return (
    <header className="header">
      <div className="header-left">
        <div className="logo">
          <svg width="24" height="24" viewBox="0 0 24 24" fill="none">
            <path d="M12 2L12 16M12 16L7 11M12 16L17 11M4 18H20" stroke="url(#grad)" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"/>
            <defs><linearGradient id="grad" x1="4" y1="2" x2="20" y2="18"><stop stopColor="#6c5ce7"/><stop offset="1" stopColor="#a29bfe"/></linearGradient></defs>
          </svg>
        </div>
        <h1 className="title">Download Manager</h1>
      </div>

      <div className="header-center">
        <input
          type="text"
          className="search-input"
          placeholder="Search downloads..."
          value={searchText}
          onChange={(e) => setSearchText(e.target.value)}
        />
      </div>

      <div className="header-right">
        <button className="btn-icon" onClick={() => navigator.clipboard.readText().then(text => {
          const event = new CustomEvent('paste-url');
          window.dispatchEvent(event);
        })} title="Paste from clipboard">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none">
            <path d="M16 4H20C20.5304 4 21.0391 4.21071 21.4142 4.58579C21.7893 4.96086 22 5.46957 22 6V20C22 20.5304 21.7893 21.0391 21.4142 21.4142C21.0391 21.7893 20.5304 22 20 22H4C3.46957 22 2.96086 21.7893 2.58579 21.4142C2.21071 21.0391 2 20.5304 2 20V6C2 5.46957 2.21071 4.96086 2.58579 4.58579C2.96086 4.21071 3.46957 4 4 4H8M16 4C16.5304 4 17.0391 4.21071 17.4142 4.58579C17.7893 4.96086 18 5.46957 18 6V20C18 20.5304 17.7893 21.0391 17.4142 21.4142C17.0391 21.7893 16.5304 22 16 22M16 4L14 2C13.8674 1.86745 13.6793 1.78028 13.484 1.75116C13.2886 1.72204 13.0904 1.75235 12.909 1.83809C12.7276 1.92384 12.5711 2.06143 12.4575 2.23358C12.3439 2.40573 12.2777 2.60544 12.2675 2.81183L12 6" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
          </svg>
        </button>
        <button className="btn-add" onClick={onAdd}>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
            <path d="M12 5V19M5 12H19" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round"/>
          </svg>
          Add Download
        </button>
        <button className="btn-icon" onClick={onSettings}>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none">
            <path d="M12 15C13.6569 15 15 13.6569 15 12C15 10.3431 13.6569 9 12 9C10.3431 9 9 10.3431 9 12C9 13.6569 10.3431 15 12 15Z" stroke="currentColor" strokeWidth="2"/>
            <path d="M19.4 15C19.2669 15.267 19.2272 15.5662 19.286 15.8531C19.3448 16.14 19.4995 16.401 19.73 16.59L19.73 16.59C19.9609 16.7799 20.1909 17.0109 20.4882 17.1321C20.7856 17.2533 21.1084 17.2617 21.41 17.155C21.7117 17.0483 21.9807 16.8327 22.1725 16.5493C22.3643 16.2659 22.4711 15.9259 22.477 15.577C22.4829 15.2281 22.3878 14.8855 22.207 14.602C22.0262 14.3185 21.7664 14.109 21.46 13.99C21.1921 13.7237 21.0164 13.3937 20.9584 13.037C20.9004 12.6804 20.9631 12.3174 21.1372 12.0031L21.1372 12.0031C21.2703 11.7361 21.3099 11.4368 21.2511 11.1499C21.1923 10.863 21.0377 10.602 20.807 10.41L20.807 10.41C20.5761 10.2201 20.3461 9.98911 20.0488 9.86791C19.7514 9.74671 19.4286 9.73829 19.127 9.845C18.8253 9.9517 18.5563 10.1673 18.3645 10.4507C18.1727 10.7341 18.0659 11.0741 18.06 11.423C18.0541 11.7719 18.1492 12.1145 18.33 12.398C18.4631 12.5681 18.5247 12.7776 18.5089 12.987C18.4932 13.1964 18.4008 13.3963 18.241 13.55L18.241 13.55C18.0103 13.7399 17.7803 13.9709 17.483 14.0921C17.1856 14.2133 16.8628 14.2217 16.561 14.115C16.2593 14.0083 15.9903 13.7927 15.7985 13.5093C15.6067 13.2259 15.4999 12.8859 15.494 12.537C15.4881 12.1881 15.5832 11.8455 15.764 11.562C15.9448 11.2785 16.2046 11.069 16.51 10.95C16.7779 10.6837 16.9536 10.3537 17.0116 9.997C17.0696 9.64037 17.0069 9.27745 16.8328 8.9631L16.8328 8.9631C16.6997 8.6961 16.6601 8.39685 16.7189 8.10994C16.7777 7.82303 16.9323 7.562 17.163 7.37L17.163 7.37C17.3939 7.1801 17.6239 6.94911 17.9212 6.82791C18.2186 6.70671 18.5414 6.69829 18.843 6.805C19.1447 6.9117 19.4137 7.1273 19.6055 7.4107C19.7973 7.6941 19.9041 8.0341 19.91 8.383C19.9159 8.73192 19.8208 9.07453 19.64 9.358C19.5069 9.5281 19.4453 9.73761 19.461 9.947C19.4767 10.1564 19.5692 10.3563 19.729 10.51L19.729 10.51" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
          </svg>
        </button>
      </div>
    </header>
  );
}
