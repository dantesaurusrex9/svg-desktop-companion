export function Hero() {
  return (
    <section className="hero-section">
      <div className="hero-content">
        <h1 className="hero-title">DesktopCompanion</h1>
        <p className="hero-pitch">
          SVG companions that live on your desktop, react to your typing,
          and chat through Codex or Claude Code.
        </p>
        <div className="feature-row">
          <div className="feature-item">
            <svg
              className="feature-icon"
              viewBox="0 0 20 20"
              fill="none"
              aria-hidden="true"
            >
              <rect x="2" y="3" width="16" height="11" rx="2" stroke="currentColor" strokeWidth="1.5" />
              <path d="M7 17h6M10 14v3" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
            </svg>
            <span>Desktop companions</span>
          </div>
          <div className="feature-item">
            <svg
              className="feature-icon"
              viewBox="0 0 20 20"
              fill="none"
              aria-hidden="true"
            >
              <path d="M4 8h12M4 12h8" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
              <circle cx="15" cy="12" r="1.5" fill="currentColor" />
            </svg>
            <span>Typing reactions</span>
          </div>
          <div className="feature-item">
            <svg
              className="feature-icon"
              viewBox="0 0 20 20"
              fill="none"
              aria-hidden="true"
            >
              <path
                d="M3 5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H7l-4 3V5z"
                stroke="currentColor"
                strokeWidth="1.5"
                strokeLinejoin="round"
              />
            </svg>
            <span>AI chat</span>
          </div>
          <div className="feature-item">
            <svg
              className="feature-icon"
              viewBox="0 0 20 20"
              fill="none"
              aria-hidden="true"
            >
              <circle cx="10" cy="10" r="7" stroke="currentColor" strokeWidth="1.5" />
              <path d="M10 7v3l2 2" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round" />
            </svg>
            <span>Marketplace</span>
          </div>
        </div>
      </div>
    </section>
  );
}
