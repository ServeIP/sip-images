# sip-images

Container images for SIP Games, the ServeIP game hosting platform. The game
node daemon (`serveip-gamed`) runs every game server and every install script in
one of these images. Its `docker.image_allowlist` only allows
`ghcr.io/serveip/sip-images/`, so recipes in ServeIP Core must point at the
images below, not at the upstream registries.

This repository is a fork of [pterodactyl/yolks](https://github.com/pterodactyl/yolks)
(MIT), trimmed to the games SIP Games sells. See [NOTICE](NOTICE).

## Images

Every image is `ghcr.io/serveip/sip-images/<family>:<tag>`, built from
`<family>/<tag>/Dockerfile`.

| Image | Directory | Platforms | Used for |
|---|---|---|---|
| `java:8`, `java:11`, `java:16`, `java:17`, `java:21`, `java:25` | `java/<n>` | amd64, arm64 | Minecraft Java (Paper, Purpur, Vanilla, Fabric, Forge, NeoForge, CurseForge) |
| `games:rust` | `games/rust` | amd64 | Rust |
| `games:source` | `games/source` | amd64 | Source engine servers (Counter-Strike: Source and other srcds games) |
| `games:valheim` | `games/valheim` | amd64 | Valheim (vanilla, BepInEx, Valheim Plus) |
| `steamcmd:debian` | `steamcmd/debian` | amd64 | Palworld and other native Linux SteamCMD servers |
| `steamcmd:sniper` | `steamcmd/sniper` | amd64 | Counter-Strike 2 (Steam Runtime 3 "sniper") |
| `steamcmd:proton` | `steamcmd/proton` | amd64 | Palworld (Proton variant, for Windows-only mods) |
| `installers:alpine` | `installers/alpine` | amd64, arm64 | install scripts of the Paper, Purpur and Vanilla recipes |
| `installers:debian` | `installers/debian` | amd64 | install scripts of the SteamCMD recipes, NeoForge |
| `installers:java_8`, `java_11`, `java_17`, `java_21`, `java_25` | `installers/java_<n>` | amd64, arm64 | install scripts of Forge, Fabric and CurseForge (they run the mod loader installer) |

Run images start as the user `container` in `/home/container`, the layout the
daemon and the recipes expect. Installer images run as root and only exist to
save download time during installs.

### Mapping upstream egg images

The Pterodactyl and Pelican eggs we import name upstream images. Core rewrites
them on import:

| Upstream image | SIP image |
|---|---|
| `ghcr.io/pterodactyl/yolks:java_<n>`, `ghcr.io/pelican-eggs/yolks:java_<n>`, `ghcr.io/parkervcp/yolks:java_<n>` | `ghcr.io/serveip/sip-images/java:<n>` |
| `ghcr.io/pterodactyl/games:<game>`, `ghcr.io/pelican-eggs/games:<game>`, `ghcr.io/parkervcp/games:<game>` | `ghcr.io/serveip/sip-images/games:<game>` |
| `ghcr.io/pterodactyl/steamcmd:<tag>`, `ghcr.io/parkervcp/steamcmd:<tag>`, `ghcr.io/pelican-eggs/steamcmd:<tag>` | `ghcr.io/serveip/sip-images/steamcmd:<tag>` |
| `ghcr.io/pterodactyl/installers:<tag>`, `ghcr.io/parkervcp/installers:<tag>`, `ghcr.io/pelican-eggs/installers:<tag>` | `ghcr.io/serveip/sip-images/installers:<tag>` |

A recipe whose image has no SIP counterpart here cannot run until the image is
added.

## Building

CI is off by policy, images are built and pushed by hand with
[build.sh](build.sh) and docker buildx:

```sh
echo "$GHCR_TOKEN" | docker login ghcr.io -u <github user> --password-stdin
docker buildx create --use                                 # once, docker-container driver
docker run --privileged --rm tonistiigi/binfmt --install arm64   # once, for arm64 builds

./build.sh java/21 games/rust steamcmd/sniper    # selected images
./build.sh --all                                 # every image
./build.sh --list                                # list the image directories
PUSH=0 ./build.sh java/21                        # build without pushing
PLATFORMS=linux/amd64 ./build.sh java/21         # override the platforms
```

The script tags `ghcr.io/serveip/sip-images/<family>:<tag>` (override the prefix
with `REGISTRY`), sets the `org.opencontainers.image.source`, `revision` and
`created` labels, and uses the family directory as build context when it holds
the shared `entrypoint.sh` (`java`, `steamcmd`).

Rebuild monthly, and right away for security fixes in a base image or a JDK, so
the images pick up current packages. After a rebuild, restart a test server on
each changed image before customers do.

The ghcr.io packages must be public (or the nodes must have a pull credential):
`serveip-gamed` pulls them without a login.

## Adding an image

1. Add `<family>/<tag>/Dockerfile`. Keep the `container` user and
   `/home/container`, and the `org.opencontainers.image.source` label pointing
   at this repository.
2. If it only builds for amd64, nothing else is needed; for arm64 too, add it to
   `platforms_for` in `build.sh`.
3. Add it to the tables above, build it, and map it in Core's recipe import.

## Upstream sync

Once a month, compare with `upstream/master` (pterodactyl/yolks) and the
pelican-eggs/yolks installers, and take over fixes to the images we keep
(`git cherry-pick -x`). Images we deleted stay deleted.

## License

MIT, see [LICENSE.md](LICENSE.md) and [NOTICE](NOTICE).
