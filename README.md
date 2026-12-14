# Xvnc for macOS

This repository builds the TigerVNC X server for private, per-session X11 displays on macOS. It targets macOS 14 or later on Apple Silicon and Intel and uses the libraries, fonts and keyboard tools in [XQuartz](https://www.xquartz.org/) under `/opt/X11`.

## Install

Download the archive for your Mac and `SHA256SUMS` from the [same release](https://github.com/LeeEirc/xvnc/releases/latest).

| Processor | Archive |
| --- | --- |
| Apple Silicon | `xvnc-darwin-arm64.tar.gz` |
| Intel | `xvnc-darwin-amd64.tar.gz` |

In the download directory, verify and unpack the archive.

```sh
case $(uname -m) in
  arm64) arch=arm64 ;;
  x86_64) arch=amd64 ;;
esac
grep "  xvnc-darwin-$arch.tar.gz$" SHA256SUMS | shasum -a 256 -c - &&
  tar -xzf "xvnc-darwin-$arch.tar.gz"
./xvnc/Xvnc -version
```

Use this build with a launcher that supplies an Xauthority cookie and a private RFB Unix socket. KoKo sets these up automatically. It starts and stops Xvnc per session. It works independently of macOS Screen Sharing. This build omits TLS and PAM support and is intended for local use.

## Automated releases

[GitHub Actions](https://github.com/LeeEirc/xvnc/actions/workflows/release.yml) builds and tests the archives on native Apple Silicon and Intel runners. Use **Run workflow** on a branch to download a test artifact. Pushing a version tag such as `v1.16.2-3` publishes the checked archives and SHA-256 checksums to Releases. Existing releases are preserved.

## Build and verify

Install XQuartz and the Xcode Command Line Tools. Run the following commands on the target Mac.

```sh
brew install autoconf automake cmake libtool pkgconf nasm
./build.sh
./test.py
```

The build verifies SHA-256 hashes before unpacking sources and uses two compiler jobs. It writes the binary archive, corresponding sources and checksums to `build/`. Extracting `xvnc-sources.tar.gz` supplies the inputs for an offline rebuild with the same tools.

The build combines TigerVNC 1.16.2, X.Org Server 21.1.26, xtrans 1.6.0 and a static libjpeg-turbo 3.2.0. The macOS patch adapts the Unix build and X server ABI. It starts automatic display allocation at 100 and preserves existing Unix sockets so concurrent servers can safely claim distinct display numbers. The test exercises RFB, X11 authentication and concurrent display shutdown.

## Licenses

TigerVNC and these build scripts are distributed under the GNU GPL v2. The archive includes upstream license notices in `xvnc/licenses/`. This software is based in part on the work of the Independent JPEG Group.
