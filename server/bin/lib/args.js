'use strict';

/**
 * Minimal, dependency-free CLI argument parser shared by bin/snapshot-page
 * and bin/journey. Not a general-purpose library — just enough to parse the
 * flag shapes these two tools use.
 *
 * spec describes each recognized flag:
 *   { name: 'wait-for', type: 'string' | 'boolean', alias?: string }
 *
 * Boolean flags don't consume a value. String flags consume the next arg.
 * Anything not matching a known flag is collected as a positional arg.
 */
function parseArgs(argv, spec) {
  const byFlag = new Map();
  for (const opt of spec) {
    byFlag.set(`--${opt.name}`, opt);
    if (opt.alias) byFlag.set(`--${opt.alias}`, opt);
  }

  const values = {};
  const positionals = [];

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    const opt = byFlag.get(arg);

    if (!opt) {
      if (arg.startsWith('--')) {
        throw new UsageError(`Unknown flag: ${arg}`);
      }
      positionals.push(arg);
      continue;
    }

    if (opt.type === 'boolean') {
      values[opt.name] = true;
      continue;
    }

    const next = argv[i + 1];
    if (next === undefined) {
      throw new UsageError(`Flag --${opt.name} requires a value`);
    }
    values[opt.name] = next;
    i++;
  }

  return { values, positionals };
}

class UsageError extends Error {}

module.exports = { parseArgs, UsageError };
