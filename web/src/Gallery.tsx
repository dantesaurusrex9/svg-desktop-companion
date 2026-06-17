import { useEffect, useState } from 'react';
import type { CatalogCompanion } from './types.ts';
import { INSTALL_COMPANION_SCRIPT_URL } from './constants.ts';

type FetchState =
  | { status: 'loading' }
  | { status: 'empty' }
  | { status: 'error' }
  | { status: 'ok'; companions: CatalogCompanion[] };

function companionInstallCmd(id: string): string {
  return `curl -fsSL ${INSTALL_COMPANION_SCRIPT_URL} | bash -s -- ${id}`;
}

function CompanionCard({ companion }: { companion: CatalogCompanion }) {
  const [open, setOpen] = useState(false);
  const [copied, setCopied] = useState(false);
  const cmd = companionInstallCmd(companion.id);

  function handleInstallClick() {
    if (!open) {
      setOpen(true);
      return;
    }
    navigator.clipboard.writeText(cmd).then(() => {
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    }).catch(() => {
      // clipboard unavailable — silently ignore
    });
  }

  return (
    <div className="companion-card">
      <div className="companion-preview">
        <img
          src={`companions/${companion.svg}`}
          alt={companion.displayName}
          className="companion-svg"
          loading="lazy"
        />
      </div>
      <div className="companion-info">
        <span className="companion-name">{companion.displayName}</span>
        <span className="companion-tagline">{companion.tagline}</span>
      </div>
      <button
        type="button"
        className={`install-btn${copied ? ' copied' : ''}`}
        onClick={handleInstallClick}
        aria-label={open ? `Copy install command for ${companion.displayName}` : `Install ${companion.displayName}`}
      >
        {open ? (copied ? 'Copied!' : 'Copy command') : 'Install'}
      </button>
      {open && (
        <code className="companion-cmd">{cmd}</code>
      )}
    </div>
  );
}

export function Gallery() {
  const [state, setState] = useState<FetchState>({ status: 'loading' });

  useEffect(() => {
    let cancelled = false;

    fetch('companions/catalog.json')
      .then((res) => {
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        return res.json() as Promise<{ companions?: CatalogCompanion[] }>;
      })
      .then((data) => {
        if (cancelled) return;
        const companions = data.companions ?? [];
        if (companions.length === 0) {
          setState({ status: 'empty' });
        } else {
          setState({ status: 'ok', companions });
        }
      })
      .catch(() => {
        if (!cancelled) setState({ status: 'empty' });
      });

    return () => { cancelled = true; };
  }, []);

  return (
    <section className="gallery-section">
      <h2 className="section-heading">Marketplace</h2>

      {state.status === 'loading' && (
        <p className="gallery-state-msg">Loading companions…</p>
      )}

      {(state.status === 'empty' || state.status === 'error') && (
        <p className="gallery-state-msg">Companions are being forged…</p>
      )}

      {state.status === 'ok' && (
        <div className="companion-grid">
          {state.companions.map((c) => (
            <CompanionCard key={c.id} companion={c} />
          ))}
        </div>
      )}
    </section>
  );
}
