// Deno script to replicate test.sh behavior using Windows-friendly commands
// Usage: deno run -A test/test.ts

import { parse as parseYaml } from "@std/yaml";
import { dirname, fromFileUrl, join, relative } from "@std/path";
import { expandGlob } from "@std/fs";
import $ from "@david/dax";

// Utilities
const here = dirname(fromFileUrl(import.meta.url));
const repo = dirname(here);

// Graceful uninstall on exit
let linked = false;
async function setup() {
  // Link plugin under test
  await $`mise plugin link dotenv-sops ${repo} --force`;
  linked = true;
}

async function cleanup() {
  if (linked) {
    await $`mise plugin uninstall dotenv-sops`.noThrow();
  }
}

// Types for expected.yaml
interface CaseSpec {
  name?: string;
  expected?: Record<string, string>;
  missing?: string[];
  mise_env?: string;
  sops?: {
    key?: { file?: string };
    key_file?: string;
  };
}

function normalizeCaseSpec(obj: unknown): CaseSpec {
  if (!obj || typeof obj !== "object") return {};
  const o = obj as Record<string, unknown>;
  const spec: CaseSpec = {};
  if (typeof o.name === "string") spec.name = o.name;
  if (o.expected && typeof o.expected === "object") {
    spec.expected = o.expected as Record<string, string>;
  }
  if (Array.isArray(o.missing)) spec.missing = o.missing as string[];
  if (typeof o.mise_env === "string") spec.mise_env = o.mise_env;
  if (o.sops && typeof o.sops === "object") {
    const sops = o.sops as Record<string, unknown>;
    spec.sops = {};
    if (sops.key && typeof sops.key === "object") {
      const key = sops.key as Record<string, unknown>;
      spec.sops!.key = {};
      if (typeof key.file === "string") spec.sops!.key!.file = key.file;
    }
    if (typeof sops.key_file === "string") {
      spec.sops!.key_file = sops.key_file as string;
    }
  }
  return spec;
}

async function main() {
  await setup();
  let pass = 0;
  let fail = 0;

  try {
    // Iterate over patterns: test/*/*/expected.yaml
    const pattern = join(here, "*", "*", "expected.yaml");
    for await (const entry of expandGlob(pattern, { includeDirs: false })) {
      const caseYamlPath = entry.path;
      const caseDir = dirname(caseYamlPath);

      // Determine name
      const parentDir = dirname(caseDir);
      const name = `${relative(here, parentDir).replace(/\\/g, "/")}/${
        relative(parentDir, caseDir).replace(/\\/g, "/")
      }`;

      // Read YAML
      const yamlText = await Deno.readTextFile(caseYamlPath);
      const parsed = parseYaml(yamlText);
      const spec = normalizeCaseSpec(parsed);

      const caseDesc = spec.name ?? "";
      if (caseDesc) {
        console.log(`==> CASE: ${name} - ${caseDesc}`);
      } else {
        console.log(`==> CASE: ${name}`);
      }

      const readKey = async () => {
        if (spec.sops?.key?.file) {
          // Read key file content, strip comment lines starting with '#'
          const keyFilePath = join(caseDir, spec.sops.key.file);
          const keyContentRaw = await Deno.readTextFile(keyFilePath);
          const filtered = keyContentRaw
            .split(/\r?\n/)
            .filter((l) => !l.startsWith("#") && l.trim() !== "")
            .join("\n");
          return { "MISE_SOPS_AGE_KEY": filtered };
        } else {
          return {};
        }
      };

      // Env setup per case
      const testEnv = {
        MISE_TRUSTED_CONFIG_PATHS: Deno.env.get("MISE_TRUSTED_CONFIG_PATHS") ??
          here,
        OUTER_ENV: "outer",
        ...(spec.mise_env ? { MISE_ENV: spec.mise_env } : {}),
        ...(await readKey()),
        ...(spec.sops?.key_file
          ? { MISE_SOPS_AGE_KEY_FILE: spec.sops.key_file }
          : {}),
      };

      // Run: mise env -J in the case directory
      const result = await $`mise env -J`.cwd(caseDir).env(testEnv).stdout(
        "piped",
      ).noThrow();
      if (result.code !== 0) {
        console.log("  [FAIL] mise env -J failed");
        fail++;
        // Print doctor
        await $`mise doctor`.cwd(caseDir).env(testEnv).noThrow();
        continue;
      }

      const json: Record<string, unknown> = result.stdoutJson;

      // Compare expected keys
      let mismatches = 0;
      const expected = spec.expected ?? {};
      for (const key of Object.keys(expected)) {
        const expVal = String(expected[key] ?? "");
        const gotVal = json[key] === undefined || json[key] === null
          ? ""
          : String(json[key]);
        if (gotVal !== expVal) {
          console.log(
            `  [MISMATCH] ${key}: got='${gotVal}' expected='${expVal}'`,
          );
          mismatches = 1;
        }
      }

      // Verify missing keys
      for (const key of spec.missing ?? []) {
        const gotVal = json[key];
        if (gotVal !== undefined && gotVal !== null && String(gotVal) !== "") {
          console.log(
            `  [MISMATCH] ${key}: should not exist but got='${String(gotVal)}'`,
          );
          mismatches = 1;
        }
      }

      if (mismatches === 0) {
        console.log("  [OK]");
        pass++;
      } else {
        await $`mise doctor`.cwd(caseDir).noThrow();
        console.log("  [FAIL]");
        fail++;
      }
    }

    console.log();
    console.log(`Summary: pass=${pass} fail=${fail}`);
    if (fail > 0) {
      Deno.exit(1);
    }
  } finally {
    await cleanup();
  }
}

if (import.meta.main) {
  await main();
}
