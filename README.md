# jush-ios-sim

The helper that drives iOS simulators for
[Jush](https://github.com/jush-ai/jush)'s `jush mobile`. It runs on an Apple
silicon Mac with Xcode, and:

- lists, boots and shuts down simulators;
- taps, swipes, types, rotates, and folds and opens a foldable;
- streams a simulator's screen, takes its screenshots and records it;
- reads the elements on the screen.

It links Meta's [idb](https://github.com/facebook/idb) and carries idb's guest
bridge, which runs inside the simulator.

It has a repository of its own because only a Mac with Xcode can build it.
`jush-mobile` downloads a release by its SHA-256 when it is built and carries
it, so Jush itself builds on Linux.

## How Jush uses it

`jush-ios-sim list`, `boot <udid>` and `shutdown <udid>` print JSON and end.
`jush-ios-sim serve` drives the simulators a conversation opened, over standard
input and output. `crates/plugin-mobile/command/src/ios/helper.rs` in
`jush-ai/jush` describes that protocol. Every path in this repository's comments
that starts with `crates/` is in `jush-ai/jush`.

A `jush-mobile` always runs the helper it carries, so the protocol needs no
compatibility between versions: change both sides together.

## Change it

1. Build the archive on an Apple silicon Mac with Xcode, its iOS platform and
   zstd:

   ```sh
   ./build.sh
   ```

2. Build Jush with it, named by its absolute path, and try the change on a
   simulator:

   ```sh
   JUSH_MOBILE_IOS_HELPER_ARCHIVE=/<path>/jush-ios-sim/out/jush-ios-sim.tar.zst \
     cargo build --workspace
   ```

3. Merge the change here, then publish the next release. Releases are numbered
   `1`, `2`, …:

   ```sh
   gh workflow run release.yml -f release=<number> -f publish=true
   ```

4. In `jush-ai/jush`, put the release's number and the SHA-256 of
   `jush-ios-sim.tar.zst` into `crates/plugin-mobile/command/build.rs`, in the
   commit that changes the Rust side.

## License

[MIT + NO CLAUDE License (MITNC-1.0)](LICENSE), as all of Jush is. idb is MIT
([LICENSE-idb](LICENSE-idb)); the archive carries both.
