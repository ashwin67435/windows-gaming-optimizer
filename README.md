# windows-gaming-optimizer

One script that sets up a fresh Windows 11 install for low-latency competitive gaming, mainly Valorant.
It was tuned on a Ryzen 5 5600G + RTX 3060 with wired Ethernet, but nothing in it depends on that hardware.

## How to run

1. Finish Windows setup and install your GPU driver.
2. Optional but recommended: install Valorant and another browser first. The script removes Edge.
3. Double-click `Run-Optimize.cmd` and click **Yes** when Windows asks for admin rights.
4. Restart when it asks.

It's safe to run more than once, for example after a big Windows update brings apps back.

## What it changes

| Section | Changes |
|---|---|
| Restore point | Creates a System Restore point and backs up every registry key it changes to `%USERPROFILE%\GamingTweaks\backup-<date>` |
| Game settings | Game Mode on, Game DVR off, hardware-accelerated GPU scheduling on, Valorant set to the high-performance GPU, game scheduling priorities raised, mouse acceleration off, transparency off |
| Power | Ultimate Performance plan (created if missing), CPU always at 100% with no core parking, USB and PCIe power saving off, no sleep |
| Network | On wired adapters: Energy-Efficient Ethernet, Green Ethernet, power saving, interrupt moderation, flow control and wake-on-LAN off |
| Privacy | Diagnostic data, ads, tips, suggestions, Bing/web search in Start, Copilot, Recall and background apps off |
| Apps | Removes Clipchamp, Bing apps, Office hub, Solitaire, Outlook (new), Teams (personal), Phone Link, To Do, Dev Home, Widgets and similar. Removes OneDrive **only if it is not signed in** |
| Services | Disables Nahimic (a known cause of stutter), Maps, retail demo, fax, location and remote registry |
| Edge | Uninstalls the Edge browser and blocks its reinstall. **Keeps WebView2**, which other apps need |
| Memory Integrity | Turns off Core Isolation → Memory Integrity (HVCI) for better frame times. This is a security trade-off |

To skip a section, set its switch at the top of `Optimize-GamingPC.ps1` to `$false`, for example `$DoRemoveEdge = $false`.

## Do these by hand

- NVIDIA Control Panel → Power management mode → **Prefer maximum performance**
- Valorant → NVIDIA Reflex → **On + Boost**, Fullscreen, VSync off
- Settings → Apps → Default apps → set your browser

## Undo

- Use System Restore to go back to the point named "Before Optimize-GamingPC", or
- double-click the `.reg` files in the backup folder.
- Turn Memory Integrity back on in Windows Security → Device security → Core isolation, for example if Vanguard asks for it.
- Removed apps can be reinstalled from the Microsoft Store, and Edge from microsoft.com/edge. Before reinstalling Edge, delete `Install{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}` under `HKLM\SOFTWARE\Policies\Microsoft\EdgeUpdate`.

Use at your own risk. Read the script before running it.
