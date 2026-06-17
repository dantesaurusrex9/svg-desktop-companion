import { useState } from 'react';
import { INSTALL_SCRIPT_URL } from './constants.ts';

const INSTALL_CMD = `curl -fsSL ${INSTALL_SCRIPT_URL} | bash`;

export function Install() {
  const [copied, setCopied] = useState(false);

  function handleCopy() {
    navigator.clipboard.writeText(INSTALL_CMD).then(() => {
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    }).catch(() => {
      // clipboard unavailable (non-HTTPS / no permission) — silently ignore
    });
  }

  return (
    <section className="install-section">
      <h2 className="section-heading">Install</h2>
      <div className="terminal-card">
        <div className="terminal-dots" aria-hidden="true">
          <span className="dot dot-red" />
          <span className="dot dot-yellow" />
          <span className="dot dot-green" />
        </div>
        <div className="terminal-body">
          <code className="terminal-cmd">{INSTALL_CMD}</code>
          <button
            type="button"
            className={`copy-btn${copied ? ' copied' : ''}`}
            onClick={handleCopy}
            aria-label="Copy install command"
          >
            {copied ? 'Copied!' : 'Copy'}
          </button>
        </div>
      </div>
      <p className="install-requirements">
        Requires: <strong>macOS 13+</strong>, Xcode Command Line Tools{' '}
        <span className="req-hint">(swift)</span>, git
      </p>
    </section>
  );
}
