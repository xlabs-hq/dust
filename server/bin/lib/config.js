'use strict';

/**
 * Shared configuration for the journey/snapshot CLIs: the app under test and
 * the browser to drive it with. Both are overridable by flag or env var, so
 * the same tools work unmodified in an ordinary checkout, a worktree, or CI.
 */

const DEFAULT_BASE_URL = 'http://localhost:7755';

/**
 * Resolve the base URL for the app under test.
 * Precedence: --base-url flag > JOURNEY_BASE_URL env > localhost:7755.
 */
function resolveBaseUrl(flagValue) {
  const raw = flagValue || process.env.JOURNEY_BASE_URL || DEFAULT_BASE_URL;
  return raw.replace(/\/+$/, '');
}

/**
 * Resolve which browser binary to drive.
 * Precedence: --chrome flag > CHROME_PATH env > undefined.
 *
 * Undefined means "use the Chromium Playwright manages", which is the default
 * on purpose — see bin/lib/browser.js. Naming a binary here opts into driving
 * that one instead.
 */
function resolveChromePath(flagValue) {
  return flagValue || process.env.CHROME_PATH || undefined;
}

/**
 * Turn a bare path (e.g. "/dev/journeys") or a full URL into an absolute URL
 * against baseUrl. Full URLs (http:// or https://) pass through untouched.
 */
function resolveUrl(baseUrl, pathOrUrl) {
  if (/^https?:\/\//i.test(pathOrUrl)) {
    return pathOrUrl;
  }
  const path = pathOrUrl.startsWith('/') ? pathOrUrl : `/${pathOrUrl}`;
  return `${baseUrl}${path}`;
}

module.exports = {
  DEFAULT_BASE_URL,
  resolveBaseUrl,
  resolveChromePath,
  resolveUrl,
};
