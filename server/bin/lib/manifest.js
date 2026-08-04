'use strict';

/**
 * Fetches the machine-readable journey manifest that DustWeb.JourneyController
 * serves at /dev/journeys/manifest.json. This is the single source of truth
 * for journeys, steps, personas, recipes, and fixtures — nothing about them
 * is hardcoded here.
 */

class ManifestUnavailableError extends Error {}

async function fetchManifest(baseUrl) {
  const url = `${baseUrl}/dev/journeys/manifest.json`;
  let response;

  try {
    response = await fetch(url);
  } catch (err) {
    throw new ManifestUnavailableError(
      `no manifest at ${url} — is the dev server running? (${err.message})`,
    );
  }

  if (!response.ok) {
    throw new ManifestUnavailableError(
      `no manifest at ${url} — is the dev server running? (HTTP ${response.status})`,
    );
  }

  let manifest;
  try {
    manifest = await response.json();
  } catch (err) {
    throw new ManifestUnavailableError(
      `manifest at ${url} did not return valid JSON (${err.message})`,
    );
  }

  return normalizeManifest(manifest);
}

// Flatten journeys[].steps[] into a single list, each tagged with its
// journey key/task and a dotted id ("journey.step"), matching what the
// server already puts in the manifest — this just guards against a
// manifest that omits those computed fields.
function normalizeManifest(manifest) {
  const journeys = manifest.journeys || [];
  const steps = [];

  for (const journey of journeys) {
    for (const step of journey.steps || []) {
      const id = step.id || `${journey.key}.${step.key}`;
      steps.push({
        ...step,
        id,
        journey: step.journey || journey.key,
        task: step.task || journey.task,
        entry_path: step.entry_path || `/dev/journeys/enter/${journey.key}/${step.key}`,
      });
    }
  }

  const recipes = (manifest.recipes || []).map((recipe) => ({
    ...recipe,
    id: `${recipe.journey}.${recipe.key}`,
    entry_path:
      recipe.entry_path || `/dev/journeys/enter/${recipe.journey}/${recipe.entry_step}`,
  }));

  const fixtures = (manifest.fixtures || []).map((fixture) => ({
    ...fixture,
    path: fixture.path || `/dev/journeys/fixtures/${fixture.name}`,
  }));

  return {
    personas: manifest.personas || [],
    journeys,
    steps,
    recipes,
    fixtures,
  };
}

module.exports = { fetchManifest, ManifestUnavailableError };
