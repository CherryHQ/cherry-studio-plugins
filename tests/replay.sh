#!/usr/bin/env bash
# Run the workflow's own shell steps against synthetic npm responses and a local Git remote.
set -euo pipefail
host=$(cd "${1:?Pass a Cherry Studio checkout with dependencies installed}" && pwd)
workflow=$(cd "$(dirname "$0")/.." && pwd)/.github/workflows/registry.yml
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
tmp=$PWD
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=file
export RUNNER_TEMP=$tmp/run GITHUB_OUTPUT=$tmp/output ISSUE_TITLE='Submit @alice/cherry-plugin-notes' ISSUE=7
mkdir -p tools build/com.cherryai.studio/ui previous/community
ln -s "$host/node_modules" tools/node_modules
ln -s "$host/scripts" tools/scripts
# Extract both literal run blocks, keeping the workflow as the only copy.
awk '
  /^        run: \|/ { n++; active=1; next }
  /^      - |^  [a-z]+:/ { active=0 }
  active { sub(/^          /,""); print > ("step" n) }
' "$workflow"
test -s step1 && test -s step2
touch previous/community/.gitkeep
printf 'throw new Error("archive code ran")\n' >build/com.cherryai.studio/ui/index.mjs
cli() { (cd tools && node --import tsx scripts/official-plugins/cli.ts "$@"); }
cli schemas --community ../schemas
for version in 1.0.0 1.0.1-alpha.lock 1.0.1; do
  jq --arg v "$version" '.version=$v' schemas/examples/community.json > build/plugin.json
  cli pack --community ../build "../$version" >/dev/null
done
cat > mock.mjs <<'JS'
import { readFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
const root = 'https://registry.npmjs.org/'
globalThis.fetch = async url => {
  const long = process.env.LONG_OWNER && url.startsWith(root + '@' + process.env.LONG_OWNER)
  const name = long ? '@' + process.env.LONG_OWNER + '/cherry-plugin-notes' : '@alice/cherry-plugin-notes'
  const version = long ? process.env.LONG_VERSION : process.env.VERSION
  const bytes = readFileSync(long ? process.env.LONG_TGZ : process.env.TGZ)
  if (url === root + name + '/-/cherry-plugin-notes-' + version + '.tgz') return new Response(bytes)
  if (['latest', version].some(tag => url === root + name.replace('/', '%2f') + '/' + tag)) {
    return Response.json({ name, version, dist: { integrity: 'sha512-' + createHash('sha512').update(bytes).digest('base64') } })
  }
  throw new Error('Unexpected URL ' + url)
}
JS
export NODE_OPTIONS="--import=$tmp/mock.mjs"
inspect() {
  rm -rf "$RUNNER_TEMP"
  mkdir "$RUNNER_TEMP"
  export GITHUB_EVENT_NAME=$1 VERSION=$2 TGZ="$tmp/$2/package.tgz"
  (cd tools && bash ../step1)
}
(cd tools && node --import tsx scripts/official-plugins/registryCli.ts index ../previous ../previous) > previous/index.json
cp -R previous candidate
inspect issues 1.0.0
grep -Fx 'updates=["alice.notes@1.0.0"]' output
test ! -f candidate/community/alice.notes.json
git init -q -b main candidate
git -C candidate add .
git -C candidate -c user.name=test -c user.email=test@example.org commit -qm seed
git clone -q --bare candidate remote
git -C candidate remote add origin "$tmp/remote"
export CHANGE=alice.notes@1.0.0
# Stub GitHub calls. Only the temporary local Git remote may be written.
cat > gh <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$RUNNER_TEMP/gh.log"
SH
chmod +x gh
export PATH="$tmp:$PATH"
(cd candidate && bash ../step2 && bash ../step2)
test "$(grep -c "^pr create --head review/$CHANGE --base main " run/gh.log)" = 2
git --git-dir=remote show main:index.json | cmp - previous/index.json
git --git-dir=remote show "review/$CHANGE:index.json" | cmp - candidate/index.json
inspect pull_request 1.0.0
(cd tools && node --import tsx scripts/official-plugins/registryCli.ts preview ../candidate alice.notes "$TGZ" 1.0.0 2.3.0) | jq -e '.source=="community"'
cp candidate/community/*.json previous/community/
cp candidate/index.json previous/
echo ' ' >> candidate/index.json
if inspect pull_request 1.0.0; then exit 1; fi
cp previous/index.json candidate/
inspect schedule 1.0.0
tail -1 output | grep -Fx 'updates=[]'
inspect schedule 1.0.1-alpha.lock
export CHANGE=alice.notes@1.0.1-alpha.lock
(cd candidate && bash ../step2)
branch=$(awk '/^pr create --head / {print $4}' run/gh.log)
git --git-dir=remote show "$branch:index.json" | jq -e '.plugins[0].version=="1.0.1-alpha.lock"'
cp previous/community/*.json candidate/community/
cp previous/index.json candidate/
inspect schedule 1.0.1
tail -1 output | grep -Fx 'updates=["alice.notes@1.0.1"]'
jq -e '.plugins[0].version=="1.0.1"' run/proposals/alice.notes@1.0.1/index.json
cmp candidate/index.json previous/index.json
jq ' .listed=false' previous/community/alice.notes.json > candidate/community/alice.notes.json
printf '{\n  "format": 1,\n  "plugins": []\n}\n' > candidate/index.json
inspect pull_request 1.0.1
jq '.pin.version="999.0.0"' candidate/community/alice.notes.json > bad.json
mv bad.json candidate/community/alice.notes.json
if inspect pull_request 1.0.1 2>unlist.log; then exit 1; fi
grep -F "retain the reviewed pin" unlist.log

# A 257-byte id@version must leave room for the other scheduled proposal.
cp previous/community/*.json candidate/community/
cp previous/index.json candidate/
LONG_OWNER=$(printf '%058d' 0 | tr 0 a)
export LONG_OWNER LONG_VERSION LONG_TGZ
id="$LONG_OWNER.notes"
for LONG_VERSION in 1.0.0 "1.0.1-$(printf '%0186d' 0 | tr 0 b)"; do
  jq --arg id "$id" --arg v "$LONG_VERSION" '.name=$id | .version=$v' schemas/examples/community.json > build/plugin.json
  cli pack --community ../build "../long-$LONG_VERSION" >/dev/null
  LONG_TGZ="$tmp/long-$LONG_VERSION/package.tgz"
  if [[ $LONG_VERSION == 1.0.0 ]]; then
    (cd tools && node --import tsx scripts/official-plugins/registryCli.ts propose ../previous "@$LONG_OWNER/cherry-plugin-notes")
    cp "previous/community/$id.json" candidate/community/
  fi
done
inspect schedule 1.0.1
updates=$(tail -1 output | cut -d= -f2-)
jq -e 'length == 2 and index("alice.notes@1.0.1") != null' <<< "$updates"
CHANGE=$(jq -er '.[] | select(startswith($id + "@"))' --arg id "$id" <<< "$updates")
(cd candidate && bash ../step2 && bash ../step2)
branch=$(awk '/^pr create --head / {print $4; exit}' run/gh.log)
git --git-dir=remote show "$branch:community/$id.json" | jq -e --arg v "$LONG_VERSION" '.pin.version == $v'
grep -Fq "$LONG_VERSION" run/gh.log
echo 'Registry replay passed'
