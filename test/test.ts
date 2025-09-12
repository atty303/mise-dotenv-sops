import * as fs from "@std/fs";
import * as yaml from "@std/yaml";
import * as path from "@std/path";
import $ from "@david/dax";
import * as z from "zod";

const here = path.dirname(path.fromFileUrl(import.meta.url));

// Types for expected.yaml
const CaseSpecSchema = z.object({
  name: z.string().optional(),
  failure: z.boolean().optional(),
  expected: z.record(z.string(), z.string()).optional(),
  missing: z.array(z.string()).optional(),
  mise_env: z.string().optional(),
  sops: z.object({
    key: z.object({
      file: z.string().optional(),
    }).optional(),
    key_file: z.string().optional(),
  }).optional(),
});

async function main() {
  await $`mise plugin link dotenv-sops ${path.dirname(here)} --force`;

  let pass = 0;
  let fail = 0;

  try {
    // Iterate over patterns: test/*/*/expected.yaml
    const pattern = path.join(here, "*", "*", "expected.yaml");
    for await (const entry of fs.expandGlob(pattern, { includeDirs: false })) {
      const caseYamlPath = entry.path;
      const caseDir = path.dirname(caseYamlPath);

      // Determine name
      const parentDir = path.dirname(caseDir);
      const name = `${path.relative(here, parentDir)}/${
        path.relative(parentDir, caseDir)
      }`;

      // Read YAML
      const yamlText = await Deno.readTextFile(caseYamlPath);
      const parsed = yaml.parse(yamlText);
      const spec = CaseSpecSchema.parse(parsed);

      console.log(`==> CASE: ${name} - ${spec.name}`);

      const readKey = async () => {
        if (spec.sops?.key?.file) {
          // Read key file content, strip comment lines starting with '#'
          const keyFilePath = path.join(caseDir, spec.sops.key.file);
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
          ? {
            MISE_SOPS_AGE_KEY_FILE: (() => {
              const relPath = Deno.build.os === "windows"
                ? spec.sops.key_file.replace(/\//g, "\\")
                : spec.sops.key_file;
              return path.join(caseDir, relPath);
            })(),
          }
          : {}),
      };

      // Run: mise env -J in the case directory
      const result = await $`mise env -J`.cwd(caseDir).env(testEnv).stdout(
        "piped",
      ).noThrow();
      if (!spec.failure && result.code !== 0) {
        console.log("  [FAIL] mise env -J failed");
        fail++;
        if (Deno.env.get("TEST_MISE_DOCOTR") != null) {
          await $`mise doctor`.cwd(caseDir).env(testEnv).noThrow();
        }
        continue;
      } else if (spec.failure) {
        console.log("  [OK] mise env -J failed expectedly");
        pass++;
        continue;
      }

      const json: Record<string, unknown> = result.stdoutJson;

      // Compare expected keys
      let mismatches = false;
      const expected = spec.expected ?? {};
      for (const key of Object.keys(expected)) {
        const expVal = String(expected[key] ?? "");
        const gotVal = json[key] == null ? "" : String(json[key]);
        if (gotVal !== expVal) {
          console.log(
            `  [MISMATCH] ${key}: got='${gotVal}' expected='${expVal}'`,
          );
          mismatches = true;
        }
      }

      // Verify missing keys
      for (const key of spec.missing ?? []) {
        const gotVal = json[key];
        if (gotVal != null && String(gotVal) !== "") {
          console.log(
            `  [MISMATCH] ${key}: should not exist but got='${String(gotVal)}'`,
          );
          mismatches = true;
        }
      }

      if (!mismatches) {
        console.log("  [OK]");
        pass++;
      } else {
        if (Deno.env.get("TEST_MISE_DOCOTR") != null) {
          await $`mise doctor`.cwd(caseDir).noThrow();
        }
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
    await $`mise plugin uninstall dotenv-sops`.noThrow();
  }
}

if (import.meta.main) {
  await main();
}
