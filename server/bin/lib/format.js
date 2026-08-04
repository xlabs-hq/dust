'use strict';

/**
 * Tiny ANSI color helper. No dependency — these tools only need a handful
 * of colors for terminal output, and pulling in chalk for that isn't worth
 * the extra devDependency.
 */

const isTTY = process.stdout.isTTY;

function wrap(code) {
  return (str) => (isTTY ? `\x1b[${code}m${str}\x1b[0m` : String(str));
}

module.exports = {
  green: wrap(32),
  red: wrap(31),
  yellow: wrap(33),
  cyan: wrap(36),
  gray: wrap(90),
  bold: wrap(1),
};
