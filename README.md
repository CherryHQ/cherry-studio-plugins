# Cherry Studio community plugins

Community authors publish their own npm packages. This repository reviews exact versions and serves [index.json](./index.json) from `main`. A listing is for discovery and inspection. It does not give a plugin official status, host permissions or permission to run. Desktop execution needs a separate sandbox and user consent.

## Publish from your repository

1. Pick a plugin ID in your npm scope. For example, `alice.notes` maps to `@alice/cherry-plugin-notes`. The prefixes `builtin.`, `cherry.` and `cherrystudio.` are reserved.
2. Use your build tool to produce a directory with `plugin.json` at its root and one or both of `com.cherryai.studio/ui/index.mjs` and `com.cherryai.studio/server/index.mjs`. Declare the entries, compatibility and requested host access in the manifest.
3. Until a standalone CLI is published, use a [Cherry Studio checkout](https://github.com/CherryHQ/cherry-studio/pull/29490) at the exact tools commit in [the workflow](.github/workflows/registry.yml). Use the Node and pnpm versions from that checkout and run `pnpm install --frozen-lockfile --ignore-scripts`. From that checkout run the following commands with absolute paths to your build and a fresh output directory.

```sh
pnpm plugin:schemas --community "$OUTPUT/schemas"
# Use examples/community.json in the generated directory as a manifest template.
pnpm plugin:validate --community "$BUILD/plugin.json"
pnpm plugin:pack --community "$BUILD" "$OUTPUT"
pnpm plugin:verify --community "$OUTPUT/package.tgz"
```

4. Inspect the tarball and publish those exact bytes with your own npm account using `npm publish "$OUTPUT/package.tgz" --access public --ignore-scripts`. Use a new version for every change.
5. [Submit an issue](https://github.com/CherryHQ/cherry-studio-plugins/issues/new?template=submit.yml) titled `Submit @alice/cherry-plugin-notes` with your package name, a source link and an explanation of the requested capabilities. Do not include credentials.

## Review a listing

An issue or a manual dispatch starts a read-only job. It resolves the public npm package, checks the SHA-512 integrity and manifest without installing or importing the plugin, and generates a record and index. A separate job opens a PR against `main`. The daily check proposes updates to listed packages through the same process. Moving an npm tag does not change the index.

- Review source, package identity, exact version, compatibility, integrity, entry points, hosted servers and access changes. Approve and merge manually. The PR check downloads changed active pins by exact version and compares the full generated index.
- Merge one proposal at a time. If another listing changed the index, refresh the branch and regenerate it. From the tools checkout run `node --import tsx scripts/official-plugins/registryCli.ts index "$CANDIDATE" "$PREVIOUS" > "$CANDIDATE/index.json"` with absolute paths to the proposed and current main trees.
- To unlist, set `listed` to `false` in the record, regenerate the index and submit a PR. Keep the record so its identity and version remain bound. Unlisting removes discovery only. It does not revoke an installed version.
- Read the static [community index](https://raw.githubusercontent.com/CherryHQ/cherry-studio-plugins/main/index.json) after merge. The signed official catalog on `catalog` and immutable schema tags are managed by [the host release pipeline](https://github.com/CherryHQ/cherry-studio/pull/28678). No community job needs an npm publishing token or an official signing key.

## Maintainers

Before enabling submissions, protect `main` with review and the `inspect` check, allow GitHub Actions to open pull requests, and approve generated PR checks when prompted. Keep the tool revision pinned to reviewed host code. Verify the example manifest against the published schema tag before accepting the first listing, and update the pin when the schema contract changes.

Run `bash tests/replay.sh /absolute/path/to/cherry-studio` with Git, jq, shasum and the installed tools checkout. The replay uses a local Git remote, a stub GitHub CLI and synthetic npm responses. It makes no publication requests.
