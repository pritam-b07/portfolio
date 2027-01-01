# Mission 2027

Static, responsive RRB and SSC CGL preparation portfolio. No build, external script, backend or account is required. Serve the repository root using Netlify (publish directory `.`). The old portfolio is preserved in Git history; this site's home page is `index.html`.

## Use
- Open Settings & data and import the upgraded Railway Selection Mission 2027 workbook (`.xlsx`) or a Mission JSON backup.
- The browser reads the Excel ZIP package locally using native APIs (current Chromium/Firefox/Safari with `DecompressionStream` support); no private records are committed, uploaded or transmitted.
- Record study sessions, mock / sectional tests, application dates, topic progress, and CBAT T-scores. Score rules are configurable per test (RRB +1/-1/3, CGL Tier-I +2/-0.5 defaults; verify current CEN and Tier-II pattern).
- Export a JSON backup regularly. Data is browser/profile/origin-specific and not encrypted or synced. Use the same site URL each time. Import replaces the current dataset after confirmation.
- Recruitment calendar shows Railway Board draft CEN proposal months, not exam dates. Actual CENs govern age/qualification/medical criteria and eligibility. SSC dates are intentionally unspecified.

## Local testing
Run `python -m http.server 8000` from the repository root and open `http://localhost:8000`. No credentials or external dependencies are required.
