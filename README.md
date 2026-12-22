# SwapTheIsland

Swap tap and hold on the Dynamic Island for the **Now Playing** and **Timer** elements.

- Tap expands the element (what hold does by default).
- Hold opens the app (what tap does by default).
- Every other element (calls, maps, Live Activities...) keeps its stock gestures.
- No options to configure.

## Build

<details>
<summary>Build instructions</summary>

Build with Theos (roothide fork).

```sh
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
```

Add `STI_DEBUG=1` to log `[SwapTheIsland]` lines to the system log and to `/var/mobile/Library/Caches/SwapTheIsland.log` (inside jbroot).

</details>

## License

SwapTheIsland is licensed under the GNU General Public License, version 3 only. See [LICENSE](LICENSE).

© 2026 Qn (Đạt Nguyễn)
