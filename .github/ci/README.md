# Shared Unity UPM CI

One Docker image drives the CI of every Unity package repo on the build machine.
It bundles the Unity editor, the pipeline scripts (`/opt/upm-ci`) and an empty
Unity project template, so a package repo needs nothing but its sources, a
config file and a thin workflow.

```
docker run … unity-upm-ci:6000.5.7f1 pipeline.sh pack smoke test sonar validate publish
                                                  │    │     │    │     │        │
   npm pack ──────────────────────────────────────┘    │     │    │     │        │
   empty project + install the .tgz, compile ──────────┘     │    │     │        │
   empty project + install the sources, EditMode/PlayMode ───┘    │     │        │
   build the generated .sln, push the analysis to SonarQube ──────┘     │        │
   check the tarball against the UPM packaging rules ───────────────────┘        │
   npm publish to the local registry when the version is new ───────────────────-┘
```

## Why two projects

`smoke` installs the **packed tarball**, which Unity extracts into
`Library/PackageCache`: that is the honest clean-room test of what will be
published, but its source paths do not exist in the repo. `test` installs the
**working tree** as a local path package, so NUnit results, coverage and the
generated `.csproj` all reference real repo paths — which is what SonarCloud and
the coverage report need in order to map files and blame.

## Provisioning the machine

One script does all of it, and is safe to re-run:

```bash
.github/ci/setup-machine.sh
```

It checks Docker, disk and the runner, creates the directories, builds the
image, walks you through Unity licensing, starts SonarQube, applies the quality
criteria and finally runs the pipeline end to end. Individual steps can be run
on their own: `check`, `dirs`, `image`, `license`, `registry`, `sonarqube`,
`sonar-config`, `verify`, `publish-dry`, `summary`.

## Turning the CI on

The workflow is deliberately inert right now: its job is gated on a repository
variable, because a `runs-on: [self-hosted, linux]` job with no matching runner
online queues for 24 hours and then fails on every single push.

Once the machine is provisioned and the runner is registered and online:

1. Settings > Secrets and variables > Actions > **Secrets**: `SONAR_TOKEN`, `UPM_TOKEN`.
2. Same page, **Variables**: `UPM_REGISTRY` if it is not the default.
3. Try a manual run first — Actions > CI > *Run workflow*. A `workflow_dispatch`
   bypasses the gate on purpose, so this works before flipping anything.
4. When that run is green, add the variable `CI_ENABLED` = `true`. From then on
   every push to any branch packs, compiles and tests; the sonar and publish
   stages only run on `main`, because SonarQube Community keeps a single
   branch per project and analysing feature branches would overwrite it.

Setting `CI_ENABLED` to anything else (or deleting it) switches automatic runs
back off without touching the repo.

## Machine prerequisites

1. Docker (20.10+, for `host-gateway`) with the runner user in the `docker` group.
2. `/srv/unity-ci/license/licenses/` — the Unity 6 Personal entitlement
   license, activated once from inside the image by `setup-machine.sh license`
   (it asks for the Unity ID; an SSO account needs a password set at
   id.unity.com first). Unity no longer issues manual `.alf`/`.ulf` activations
   for Personal. The license is bound to the machine identity, so every
   container runs with `--hostname unity-ci` and mounts that folder read-write.
3. `/srv/unity-ci/cache/` — writable by the runner user. Holds the shared UPM
   package cache and one `Library` per generated project, which is what keeps
   runs after the first one short.
4. Verdaccio, started from `registry/docker-compose.yml` (port 4873) by
   `setup-machine.sh registry`. The container talks to it through
   `host.docker.internal`, mapped to the host gateway by the workflow. See
   [The package registry](#the-package-registry).
5. SonarQube, started from `sonar/docker-compose.yml` (PostgreSQL + server on
   port 9000). `setup-machine.sh sonarqube` also raises `vm.max_map_count`,
   which Elasticsearch needs.
6. Repo secrets `SONAR_TOKEN` and `UPM_TOKEN`; optional repo variable
   `UPM_REGISTRY` (default `http://host.docker.internal:4873`).

Both the registry and SonarQube are reached from inside the pipeline container
through `host.docker.internal`, which the workflow maps to the host gateway.
Neither may be bound to `127.0.0.1` only, or the container cannot see them.

## The package registry

`registry/docker-compose.yml` runs Verdaccio 6 with `registry/config.yaml`:
no uplinks (only what is published here is served), anonymous read, publish
restricted to a single account, data in the `storage` volume.

```bash
.github/ci/setup-machine.sh registry        # start it and check reachability
.github/ci/setup-machine.sh registry-user   # create the publisher, prints the token
```

Store the printed token as the `UPM_TOKEN` repository secret of every package
repo; the `publish` stage uses it on pushes to `main`. To seed the registry
with everything already released, from a directory holding the package repos
side by side (`MVVM/`, `GameBackEnd/`, `PlayFab/`, ...):

```bash
UPM_TOKEN=xxx .github/ci/setup-machine.sh publish-all
```

That runs `scripts/publish-all.sh`, which publishes every `v*` tag of every
repo (and the working tree of a repo with no tags), skipping versions the
registry already has. It only needs git, npm and jq on the host, so it can
also run from a development machine pointed at the server:

```bash
UPM_REGISTRY=http://<server>:4873 UPM_TOKEN=xxx .github/ci/scripts/publish-all.sh ~/UnityPackages
```

### Keeping the data on a USB disk

Format the disk as ext4 (exFAT/NTFS have no Unix permissions and Verdaccio
breaks on them), mount it at a fixed path by UUID with `nofail`, and point the
registry at it:

```bash
sudo mkfs.ext4 -L upm-registry /dev/sdX1          # once; erases the disk
sudo mkdir -p /mnt/upm-registry
echo 'UUID=<uuid> /mnt/upm-registry ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab
sudo mount /mnt/upm-registry
REGISTRY_STORAGE=/mnt/upm-registry .github/ci/setup-machine.sh registry
```

The step refuses to start if the path is not a mount point, so an unplugged
disk never makes Docker write the packages to the system disk. Export
`REGISTRY_STORAGE` in the shell that runs `docker compose` on later restarts
(or put it in a `.env` next to the compose file). Reading is anonymous, so
Unity needs no credentials; only publishing uses `UPM_TOKEN`.

Unity projects consume the packages through a scoped registry in their
`Packages/manifest.json`:

```json
"scopedRegistries": [
  { "name": "ajeitese", "url": "http://<server>:4873", "scopes": ["com.ajeitese"] }
]
```

## Building the image

```bash
.github/ci/docker/build.sh
```

Tags `unity-upm-ci:<unityVersion>` and `unity-upm-ci:latest` in the local
daemon. The workflow rebuilds it automatically whenever anything under
`.github/ci/` changes (it compares a hash stored as an image label), so this is
only needed for the very first run or when working on the pipeline itself.

## Running it locally

```bash
docker run --rm \
  --add-host=host.docker.internal:host-gateway \
  -v "$PWD:/workspace" \
  --hostname unity-ci \
  -v /srv/unity-ci/license/licenses:/root/.config/unity3d/Unity/licenses \
  -v /srv/unity-ci/cache:/cache \
  -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
  unity-upm-ci:6000.5.7f1 \
  pipeline.sh pack smoke test validate
```

Results land in `artifacts/`. Useful switches:

| Variable | Effect |
|---|---|
| `UPM_DRY_RUN=1` | `publish` runs `npm publish --dry-run` |
| `UPM_CI_HOME=/workspace/.github/ci/scripts` | run the repo's scripts instead of the baked ones (edit-test loop without rebuilding the image) |
| `PACKAGE_DIR`, `WORK_DIR`, `CACHE_DIR`, `ARTIFACTS_DIR` | relocate the mounts |

Add `--entrypoint bash` to poke around inside the image.

## `upm-ci.json`

Per-package configuration, read from `.github/ci/upm-ci.json`:

| Key | Meaning |
|---|---|
| `unityVersion` | Editor version; picks the image tag and the base `unityci/editor` image |
| `dependencies` | Extra packages added to the generated project's manifest |
| `testables` | Packages whose tests run (defaults to this package) |
| `scopedRegistries` | Copied verbatim into the manifest; lets a package depend on siblings from the local registry (see below) |
| `testModes` | `editmode`, `playmode`, or both |
| `coverageAssemblyFilters` | Passed to the code coverage package |
| `plugins` | Folder with test-only managed DLLs copied into `Assets/Plugins` |
| `sonar.projectKey` / `sonar.projectName` | Project on the Sonar server |
| `sonar.hostUrl` | Sonar server as seen from the container |
| `sonar.qualityFile` | Where the analysis criteria live |
| `sonar.waitForQualityGate` | Fail the run when the gate is red (default `true`) |
| `sonar.organization` | Only for SonarCloud; a self-hosted server rejects it |

Leave the whole `sonar` section out for a package with no production code
(TestCore): the workflow then skips the sonar stage on `main`.

## Analysis criteria

Everything Sonar judges the package by is versioned in
[sonar/quality.json](sonar/quality.json):

| Key | What it controls |
|---|---|
| `qualityGate` | Conditions that make the build fail — coverage, duplication, ratings, issues on new code |
| `qualityProfile` | Which C# rules are active and at what severity, on top of a parent profile |
| `customRules` | Rules built from Sonar templates, e.g. a comment regex |
| `scope` | Analysis properties: exclusions, coverage exclusions, duplication exclusions |

The first three live on the server and are pushed to it with:

```bash
SONAR_ADMIN_TOKEN=squ_xxx .github/ci/sonar/apply-quality.sh
```

That script is idempotent, rewrites the gate conditions from the file, and
associates both the gate and the profile with the project. It runs fine from
the host or inside the CI image (which is how `setup-machine.sh sonar-config`
calls it, so the host needs neither `jq` nor `curl`).

`scope` is *not* pushed: the sonar stage reads it from the same file and passes
it to the scanner, so the repo stays the single source of truth. Adding any
other `sonar.*` property there works — it is a plain property map.

Because `sonar.qualitygate.wait` is on, a red gate fails the CI run rather than
just colouring the dashboard. The seeded profile switches off two rules that
misfire on Unity code (`S1144` on lifecycle methods, `S4487` on
`[SerializeField]` fields); the `why` fields in the file explain each choice.

### Depending on other packages of the registry

A package whose `package.json` depends on `com.ajeitese.*` needs the generated
projects to find those in Verdaccio:

```json
"scopedRegistries": [
  { "name": "ajeitese", "url": "http://host.docker.internal:4873", "scopes": ["com.ajeitese"] }
]
```

The dependency must already be published at the exact version the
`package.json` asks for, so publish the dependency (push its `main`) first.

## Several package repos on one machine

All the package repos (MVVM, GameBackEnd, GameUI, PlayFab, TestCore,
NetTestKit) carry an **identical** copy of `.github/ci` and
`.github/workflows/ci.yml`; only `upm-ci.json`, `plugins/` and the `scope` of
`sonar/quality.json` are per package. Keep the shared part in sync when
changing it in one repo: the image hash only covers `docker/`, `scripts/`,
`unity-assets/` and `unity-project-template/`, so repos with diverging copies
would rebuild the image back and forth.

- **Runners**: a personal GitHub account cannot share a self-hosted runner
  between repos, so each repo gets its own runner service on the machine:
  `setup-machine.sh runners` (needs `gh` logged in, or asks for each
  registration token).
- **Serialisation**: `concurrency` only works within one repo, so the workflow
  wraps the pipeline in `flock /srv/unity-ci/cache/.pipeline.lock`. Runs of
  different repos queue on the machine instead of fighting over the license,
  the CPU and the package cache.
- **Library cache**: kept per package under `cache/library/<package>/`.
- **Secrets**: `SONAR_TOKEN` and `UPM_TOKEN` are per repo on GitHub; the same
  values go in every repo. Variable `CI_ENABLED=true` once its runner is up.
- **Sonar**: each repo has its own `sonar.projectKey`; run
  `SONAR_ADMIN_TOKEN=squ_xxx .github/ci/setup-machine.sh sonar-config` from
  each repo once to create the project and assign gate and profile.

### Adding another package repo

Copy `.github/` (minus `host-project/`), `.gitattributes` and `.npmignore`,
then write its own `upm-ci.json` and adjust the `scope` in `sonar/quality.json`.
Bring the test DLLs in `.github/ci/plugins/` if its tests use NSubstitute and
the package does not ship them itself. Add the repo to `RUNNER_REPOS` and run
`setup-machine.sh runners` on the machine.

Everything here except `upm-ci.json` and `plugins/` is package-agnostic, so it
can move to a dedicated `unity-upm-ci` repo later without changes.

## Note on layout

The CI lives under `.github/` because Unity ignores dot-folders. During the
`test` stage the repo is mounted as a local package, so a visible `ci/` folder
would be imported into the project — and its `NSubstitute.dll` would collide
with the copy in `Assets/Plugins`.
