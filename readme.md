## VAC 4.71 trial crack

What it Does:
Removes trial voice reminder by patching the VAC kernel driver vrtaucbl.sys and the control panel vcctlpan.exe


Requirements
------------
- Virtual Audio Cable 4.71 trial installed (build 4.71.0.14960, driver 4.71.0.14195) in the default location
- Administrator rights (UAC prompt)
- Secure Boot must be OFF in BIOS (test signing is ignored when disabled)
- If Core Isolation / Memory Integrity is ON and the driver fails
  to load, turn Memory Integrity off as well



How to use
----------
1. Double-click  crack.bat
2. Approve the UAC admin prompt.
3. Wait for "DONE". If it asks "Reboot now? [y/N]", type y and
   press Enter (or reboot manually afterwards).
4. After the reboot, open the VAC Control Panel.


Undo
----
Double-click  restore.bat  and approve UAC. It restores both
originals from backup\, turns test signing off, removes the test
certificate, and offers a reboot. After reboot the watermark is
gone and the unmodified trial behaves as before.


Troubleshooting
---------------
- "Secure Boot is ON": disable Secure Boot in firmware and retry.
- "unexpected vrtaucbl.sys version": this package is for VAC 4.71
  trial only.
- Driver not running after reboot: open Device Manager, find
  "Virtual Audio Cable" under Sound, video and game controllers,
  right-click -> Enable device. Then reboot again.
- To get rid of the Test Mode watermark you must restore the
  original driver (restore.bat); the patched driver requires test
  signing.
