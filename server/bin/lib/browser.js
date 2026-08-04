'use strict';

const { chromium } = require('playwright-core');

/**
 * Launch a Chromium for automation.
 *
 * By default we drive the Chromium that Playwright manages, not the Chrome you
 * browse with. That is deliberate: your everyday Chrome auto-updates on its own
 * schedule, and a Chrome newer than the installed playwright-core can fail to
 * launch. Pinning the driver to its own version-matched browser keeps these
 * tools reproducible across machines.
 *
 * Pass an explicit binary (--chrome, or CHROME_PATH) to drive something else —
 * useful for reproducing a problem in the exact browser it was reported in.
 */
async function launchBrowser({ chromePath, headless = true }) {
  const options = { headless };
  if (chromePath) {
    options.executablePath = chromePath;
  }

  try {
    return await chromium.launch(options);
  } catch (err) {
    throw new Error(describeLaunchFailure(chromePath, err));
  }
}

function describeLaunchFailure(chromePath, err) {
  const detail = String(err.message).split('\n')[0];

  const hint =
    'If every browser aborts instantly at startup, the process running this tool is ' +
    'probably sandboxed and cannot spawn one — run it from an ordinary terminal.';

  if (chromePath) {
    return (
      `failed to launch the browser at "${chromePath}": ${detail}\n` +
      'That binary may be too new for the installed playwright-core. Drop ' +
      "--chrome/CHROME_PATH to use Playwright's own version-matched Chromium.\n" +
      hint
    );
  }

  return (
    `failed to launch Playwright's Chromium: ${detail}\n` +
    'If it has never been downloaded on this machine, run:\n' +
    '  bunx playwright install chromium\n' +
    hint
  );
}

module.exports = { launchBrowser };
