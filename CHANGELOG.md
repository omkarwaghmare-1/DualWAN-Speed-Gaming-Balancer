# Changelog

All notable changes to **DualNetwork Speed in Single Router with Gaming Balancer** are documented in this file.

## [2.1.0] - 2026-11-30
### Added
- **Wi-Fi Auto-Scan & Dropout Stability Fixer** (`fix-wifi-stability.ps1` and GUI button **`Fix Wi-Fi Scan & Dropouts (Admin)`** in `NetworkOptimizer.cs` / `MainForm.cs`):
  - Disables Windows `WcmSvc\fMinimizeConnections` simultaneous-connection suppression (`0`) so Wi-Fi stays connected and auto-scans alongside Ethernet.
  - Disables Windows adapter power-off (`PnPCapabilities = 24`) and Realtek USB power-saving flags (`EnableUsbSS = 0`, `bFwCtrlLPS = 0`, `SoftwareRadioOff = 0`, `RFOff = 0`).
  - Disables USB Selective Suspend (AC & DC) in the active Windows power scheme, ensures `WlanSvc` / `WcmSvc` are running, restarts the Wi-Fi adapter, and backs up prior values to `%AppData%\DualWanBalancer\wifi-stability-backup.json` (`-Revert` supported).
- **Dedicated `Game Split (ETH:Game | WiFi:DL)` Mode** selectable manually from the Dashboard, Tray menu, or Speed Bar menu, plus automatic activation via Auto Game Mode.
- **Live Direct / Game OS Route Indicator** (`GetBestInterface("1.1.1.1")`) on the Dashboard showing whether Windows sends direct game sockets through Ethernet or Wi-Fi.
- **GitHub Pages UI Showcase** (`docs/index.html`) with live rendered screenshots (`docs/assets/*.png`) and CI/Release automation.

### Changed
- Renamed application, documentation, and executable metadata to **DualNetwork Speed in Single Router with Gaming Balancer** (`AI-Built Application` by **Omkar Waghmare**).
- Fixed `ApplyOsInterfaceMetrics` (`NetworkDiscovery.cs`) to set both IPv4 and IPv6 interface metrics (`Ethernet = 10`, `Wi-Fi = 50`) in `Combined`, `GameSplit`, and `OnlyEthernet` modes so direct game traffic stays on Ethernet while the proxy can still bind Wi-Fi.
- Fixed WinForms `&` accelerator escaping (`UseMnemonic = false`) and button/dropdown sizing in `MainForm.cs` and `SpeedBarForm.cs`.

## [2.0.0] - 2026-11-27
### Added
- Native Windows `.NET Framework 4.x` GUI application (`DualWanBalancer.exe`) built via `DualWanApp/build.ps1`.
- Floating bottom-right live **Speed & Ping Bar** (`SpeedBarForm`) with real-time download, upload, per-adapter stats, ping indicator, drag support, and click-to-open panel.
- System Tray (`NotifyIcon`) integration with dynamic mode icons, single-instance wakeup (`Mutex` + `EventWaitHandle`), `--background` startup flag, and Windows Startup (`HKCU\...\Run`) prompt & toggle.
- Pure C# async `DualWanProxyEngine` (HTTP/HTTPS `CONNECT` + SOCKS5) with automatic fallback ports (`8080..8090` / `1080..1090`), **Sticky Host Affinity**, **Lowest Ping**, **Least-Busy**, and **Weighted Round-Robin** strategies.
- `LatencyMonitor` using Win32 source-bound `IcmpSendEcho2Ex` with `TCP:443` fallback for live Ping, Jitter, and Packet Loss tracking per link.
- `GameDetector` supporting 55+ built-in PC games, custom `.exe` lists, Fullscreen + UDP heuristic detection (`GetExtendedUdpTable`), and optional `AboveNormal` priority boost.
- `NetworkOptimizer` for reversible Administrator Windows latency tweaks (`TcpAckFrequency`, `TCPNoDelay`, `NetworkThrottlingIndex`, `SystemResponsiveness`).
- Complete GitHub documentation, CI workflow, issue templates, and MIT License attributed to **Omkar Waghmare**.

## [1.0.0] - 2026-11-27
### Added
- Initial PowerShell Dual-WAN manager (`dual-wan-manager.ps1`) with `Status`, `Proxy`, `EqualMetrics`, and `Restore` modes.
- Zero-dependency Node.js HTTP/HTTPS `CONNECT` + SOCKS5 Dual-WAN load-balancing proxy (`dual-wan-proxy.js`).
