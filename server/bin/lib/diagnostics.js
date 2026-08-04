'use strict';

const { isKnownNoise } = require('./whitelist');

/**
 * Attaches listeners to a Playwright page that record everything that
 * counts as "the page is broken": page exceptions, console errors, failed
 * requests to the local app host, and non-2xx/3xx responses to the main
 * document. Known Vite dev-infrastructure noise (see whitelist.js) is
 * excluded.
 *
 * `hostname`, if given, scopes request-failure tracking to that host only
 * (e.g. "localhost") — third-party requests (fonts, analytics, etc.) never
 * fail a check.
 *
 * Returns { errors, detach() }. `errors` is populated live as events land;
 * read it after the page has settled.
 */
function attachDiagnostics(page, { hostname } = {}) {
  const errors = [];

  const onConsole = (msg) => {
    if (msg.type() === 'error') {
      errors.push({ kind: 'console', message: msg.text() });
    }
  };

  const onPageError = (err) => {
    errors.push({ kind: 'exception', message: err && err.message ? err.message : String(err) });
  };

  const onRequestFailed = (request) => {
    const url = request.url();
    if (isKnownNoise(url)) return;
    if (hostname && !sameHostname(url, hostname)) return;
    const failure = request.failure();
    errors.push({
      kind: 'request-failed',
      message: `${request.method()} ${url} — ${failure ? failure.errorText : 'failed'}`,
    });
  };

  const onResponse = (response) => {
    const request = response.request();
    if (!request.isNavigationRequest()) return;
    if (typeof response.frame === 'function' && response.frame() !== page.mainFrame()) return;
    const status = response.status();
    if (status >= 400) {
      errors.push({
        kind: 'navigation-status',
        message: `${response.url()} responded with HTTP ${status}`,
      });
    }
  };

  page.on('console', onConsole);
  page.on('pageerror', onPageError);
  page.on('requestfailed', onRequestFailed);
  page.on('response', onResponse);

  return {
    errors,
    detach() {
      page.off('console', onConsole);
      page.off('pageerror', onPageError);
      page.off('requestfailed', onRequestFailed);
      page.off('response', onResponse);
    },
  };
}

function sameHostname(urlString, hostname) {
  try {
    return new URL(urlString).hostname === hostname;
  } catch {
    return false;
  }
}

module.exports = { attachDiagnostics };
