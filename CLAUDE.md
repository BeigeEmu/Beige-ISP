# Beige ISP

The virtual dial-up ISP and telephone exchange for Beige's emulated modems: a project of its own
(BeigeEmu/Beige-ISP), independent of the emulator (BeigeEmu/Beige, checked out at
`Github\` beside this checkout). It neither needs nor builds anything of Beige's, and Beige's tests do not use it.
The two meet only on the wire (the modems' TCP line and the exchange's `BEIGE-EXCHANGE 1`
protocol, below).

The owner's ground rules, `Instructions\ground-rules.md` in the workspace, take precedence over anything
here. The workspace is the folder above this checkout.

## Building

Windows (MSYS2 UCRT64, Git Bash):
`PATH=/c/msys64/ucrt64/bin:$PATH cmake -S . -B build -G Ninja -DSTATIC_BUILD=ON -DBUILD_TESTING=ON && cmake --build build -j 3`,
then `ctest --test-dir build` (Isp.*). A release: tag `release-N` and `vN`, push them (only when
the owner says so), then
`gh workflow run release.yml --ref release-N -f release=N -f publish=true [-f platforms="windows linux macos"]`.

## What it is

- The status page's phone (`isp_phone.c`, the "Phone" tab): `/api/phone` is a
  WebSocket (an admin's request from the page's own Origin, `isp_web_phone_allowed()`; SHA-1/base64
  handshake in-file) that `http_serve()` hands over; each is a thread registering on the exchange over loopback as any
  modem (asks for 555-0100, label "Status page (browser)"), dialling/answering as VOICE, relaying
  JSON commands/events and 8000 Hz 16-bit audio (binary) to and from the browser, which resamples
  in an AudioWorklet (the page's audio runs at the browser's rate: Firefox will not mix rates) and
  plays the ring/ringback/busy tones itself. The microphone needs a secure context (127.0.0.1,
  localhost, or HTTPS through a proxy). `isp_srv` links `voice/modem_voice.c` (its own copy of Beige's codecs) for it. Test:
  `tests/web_phone_test.c` (Isp.web_phone: the test is the browser and a modem).
- Beige ISP (this repository; it was the `Xeon3D/ISP-Server` repository, then a folder inside
  BeigeEmu/Beige from 2026-10-30 to 2026-11-11, history kept): the virtual ISP and telephone
  exchange modems reach over the network. It was isp-server (`isp-server/`, `isp-server.exe`,
  `isp-server.ini`) until 2026-10-30: at start a missing `beigeisp.ini` takes over an
  `isp-server.ini` beside it (`migrate_ini()` in `beigeisp.c`, the Docker volume's too); the
  `xeon3d/beige-isp` image name is unchanged. It carries its own copies of `modem_voice.c` (`voice/`) and `modem_voice.h`
  (`include/beige/`), Beige's voice codecs: a change to the voice frames must be made in both projects.
  `isp_srv.c` is the server (listeners, exchange, .ini; start/stop for in-process tests),
  `beigeisp.c` only its command line, `isp_ui.h` its face: on Windows (`isp_ui_win.c`, a WIN32
  GUI exe, icon/manifest in `beigeisp.rc`) a log window instead of a console -- minimizing hides
  it to a notification-area icon (click: the log; right-click: status page / Exit), closing it or
  WM_CLOSE (plain `taskkill`) stops the server cleanly, `--minimized` (or a "Run: Minimized"
  shortcut) starts in the tray, usage/errors go to the parent console or a message box, and with
  stdout redirected to a file the log goes there too; elsewhere (`isp_ui_term.c`) the terminal. A
  connection opening with `BEIGE-EXCHANGE 1 ` is the exchange's (REGISTER / DIAL / ANSWER, see
  `isp_srv.h`): numbers from 555-0101 (the one asked for if free), a dial rings the line whose
  number it is or ends with (prefixes), RINGING/CONNECT/BUSY/NOANSWER/UNKNOWN, the answer's
  connection handed to the caller's thread and bridged; other numbers reach the ISP (switchable;
  explicit ISP numbers); dialling oneself is BUSY. Anything else is a plain TCP line: PPP from the
  first byte. The ISP: one session per call: PPP server
  (`ppp_framing.c` RFC 1662, `ppp_session.c` RFC 1661 LCP passive until the guest's first request;
  rejects PFC/ACFC/callback/VJ, Protocol-Rejects IPX/NBF) with: authentication none / anyone /
  accounts (`isp_settings_t.auth`, `auth_protos`; accounts in `isp.c`, `isp_account_password()`,
  names case-blind, `DOMAIN\` dropped as a fallback) by PAP, CHAP-MD5, MS-CHAP, MS-CHAP-2 (with
  the S= authenticator response; only with accounts) and CHAP-SHA1/256/384/512/SHA3-256/384/512
  (IANA 6-12), strongest asked first, the guest's NAK'd choice taken if allowed (`ppp_auth.c`: the
  arithmetic; `isp_crypto.c`: MD4/MD5/SHA-1/2/3, DES, RC4, HMAC, PBKDF2, OS random -- no library);
  IPCP DNS and WINS (`wins[2]`); CCP (`ppp_comp.c`) offering one method at a time (MPPE/MPPC option
  18, Deflate via zlib, BSD-Compress ported from RFC 1977's code, Predictor-1) and taking the
  guest's first allowed one; MPPE 40/56/128, stateless/stateful, keys from MS-CHAP (RFC 3079: NT
  hash for 128, LM hash for 40/56) or MS-CHAP-2, off/allowed/required (required: no IP until CCP
  encrypts both ways). Stateful MPPE follows Linux's kernel (proven against Windows): FLUSHED on
  flag packets and on the answer to a Reset-Request means a key change; an MPPC flush's FLUSHED
  only re-inits RC4 (RFC 3078) -- see the comments in `mppx_compress()`. Multilink (RFC 1990,
  `ppp_mp.c` reassembly/fragmenting; on by default): a link with MRRU asks `link_ready()`, and joins
  the call whose guest has the same name + endpoint discriminator (`isp.c` bundle_*): the member
  keeps LCP/auth and hands packets to the owner's `mpq` ring; the owner's IPCP/CCP/NAT serve the
  bundle and write MP fragments into members' output rings; the owner's end hangs up its members.
  pppd 2.5 bug to remember: its MS-CHAP (v1) MPPE receive key is zeroed (mppe_set_chapv1 passes one
  buffer as both keys), so v1+MPPE cannot be tested against pppd. And a libslirp instance per session (`isp_nat_slirp.c`: synthetic
  Ethernet/ARP, wall-clock timers, select()/poll() -- not WSAEventSelect, which loses FD_CONNECT --
  and no "readable" fallback, which makes libslirp send the guest ICMP unreachables). Session N
  gets 10.86.N.0/24: guest .15, gateway .2 (= host loopback), DNS .3; guests reach each other
  (guest LAN, `isp.c` routes between sessions). Each session has its own thread; other threads only
  copy bytes or snapshots under its lock (global lock before session lock). Its GUI is a web page
  (`isp_web.c`, `isp_web_page.html` embedded by `embed.cmake`) on `http_listen` (127.0.0.1 by
  default, `--http-listen`), port 2324, a thread per request (16 at most), opened at start
  (`--no-open` to skip -- always use it when testing, with `--minimized`, so no window takes
  focus). Tabs: Status (calls with auth/CCP/encryption/Multilink, a summary), Phone (the browser
  phone, the exchange's lines/calls/settings), Port forwards (libslirp hostfwd per call number),
  Settings (network, who gets in + dial-in accounts, MPPE, compression, WINS, Multilink), Log
  (`/api/log?after=N`, a 2000-line ring in `isp_srv.c`), Users. Logins (`isp_users.c`): with no users
  the page is for loopback only (Host must be a loopback name: anti-rebinding), role "local";
  the first user is the super admin (from loopback, or remotely with the setup token logged at
  start); super adds admins (all but users) and viewers (status + log); PBKDF2-SHA-256 hashes, a
  SameSite=Strict HttpOnly cookie token (sha256 kept), 12 h idle / 7 days max, 5 wrong in a minute
  locks logins for 30 s. Changes need `X-ISP-Request` (CSRF). Settings, forwards, accounts
  (plain passwords, pct-encoded: CHAP needs them) and users persist in `beigeisp.ini` next to
  the exe (`--config`; `isp_config.c` has the words). It builds with
  `cmake -S . -B build` (Linux, macOS, Windows/MSYS2), its `Dockerfile` (context: the repository;
  Alpine, libslirp built static, tests run, a static musl `--target linux-binary` too; image
  `xeon3d/beige-isp`, amd64+arm64); `.github/workflows/release.yml` (run by hand
  only) builds and tests Windows x64, Linux x86_64 (the `linux-binary` target) and macOS arm64 on GitHub's own
  runners (since 2026-12-25; no self-hosted runner and no WarpBuild: the repository is public). WSL's Ubuntu
  has docker, pppd and the build deps; root via `wsl -u root`. Tests: `tests/` (framing,
  PPP automaton, sessions and controls through libslirp to host sockets, every auth method end to
  end (`test_auth`); `crypto_test.c` RFC vectors; `comp_test.c` every codec with itself, lossy too;
  `isp_web_test.c` the page's API incl. roles; `isp_probe` drives a running Beige ISP, `--internet NAME` adds DNS + HTTP, `--hold
  SECS` keeps a call up; `exchange_test.c` the exchange in-process with sockets as modems;
  `pppd_interop.sh`, run as root on Linux, Linux's pppd as the guest for every method, MPPE,
  Deflate, BSD-Compress and Multilink with checked transfers).
