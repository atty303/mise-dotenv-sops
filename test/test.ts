import * as fs from "@std/fs";
import * as yaml from "@std/yaml";
import * as path from "@std/path";
import $ from "@david/dax";
import * as z from "zod";
import { assertFalse, assertObjectMatch } from "@std/assert";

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
type CaseSpecSchema = z.infer<typeof CaseSpecSchema>;

Deno.test.beforeAll(async () => {
  await $`mise plugin link dotenv-sops ${path.dirname(here)} --force`;
});
Deno.test.afterAll(async () => {
  await $`mise plugin uninstall dotenv-sops`.noThrow();
});

async function discovery(
  fn: (spec: CaseSpecSchema & { id: string; dir: string }) => void,
) {
  const pattern = path.join(here, "*", "*", "expected.yaml");
  for await (const entry of fs.expandGlob(pattern, { includeDirs: false })) {
    const caseYamlPath = entry.path;
    const caseDir = path.dirname(caseYamlPath);

    const parentDir = path.dirname(caseDir);
    const id = `${path.relative(here, parentDir)}/${
      path.relative(parentDir, caseDir)
    }`;

    const yamlText = await Deno.readTextFile(caseYamlPath);
    const parsed = yaml.parse(yamlText);
    const spec = CaseSpecSchema.parse(parsed);

    fn({
      ...spec,
      id,
      dir: caseDir,
    });
  }
}

await discovery((spec) => {
  Deno.test(`${spec.id}: ${spec.name}`, async () => {
    const readKey = async () => {
      if (spec.sops?.key?.file) {
        // Read key file content, strip comment lines starting with '#'
        const keyFilePath = path.join(spec.dir, spec.sops.key.file);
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
            return path.join(spec.dir, relPath);
          })(),
        }
        : {}),
    };

    // Run: mise env -J in the case directory
    const result = await $`mise env -J`.cwd(spec.dir).env(testEnv).stdout(
      "piped",
    ).noThrow();
    if (!spec.failure && result.code !== 0) {
      if (Deno.env.get("TEST_MISE_DOCTOR") != null) {
        await $`mise doctor`.cwd(spec.dir).env(testEnv).noThrow();
      }
      throw new Error(`mise env -J failed with code ${result.code}`);
    } else if (spec.failure) {
      return;
    }

    assertObjectMatch(result.stdoutJson, spec.expected ?? {});

    const resultKeys = Object.keys(result.stdoutJson);
    for (const key of spec.missing ?? []) {
      assertFalse(resultKeys.includes(key));
    }
  });
});
