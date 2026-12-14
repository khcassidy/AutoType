# AutoType

AutoType types text into another window as key presses. Use it where copy and paste do not work, for example in an RDP session or a VM console.

AutoType works in the same way as KeePass auto-type. It does not use the clipboard. It sends real key presses to the window that has the focus, and the RDP client sends those key presses to the remote session.

<img width="646" height="594" alt="image" src="https://github.com/user-attachments/assets/66b84f32-d8ae-4fcc-8327-8dc15e6eb4a5" />


## Features

- **Paste and type:** paste the text into the window, click **Type all**, and click into the target window.
- **Type a selection only:** highlight part of the text. The button changes to **Type selection**, and the tool types only the highlighted text.
- **Start delay:** a countdown, from 0 to 120 seconds, gives you time to click into the target window. The default is 3 seconds.
- **Typing speed control** for slow connections. See [Typing speed](#typing-speed).
- **Two typing modes:** Keyboard (scan codes) and Unicode. See [Typing modes](#typing-modes).
- **Safety stops:** typing stops if the focus moves to a different window. See [Safety](#safety).
- **Resume:** after a stop, continue from the stop position.
- **Estimated time:** shows the number of characters and the estimated typing time.

## Requirements

- Windows 10 or Windows 11.
- Windows PowerShell 5.1, which is part of Windows, or PowerShell 7.
- No installation and no administrator rights.

## Files

| File | Purpose |
| --- | --- |
| `AutoType.ps1` | The tool. One PowerShell script with a Windows Forms window. |
| `AutoType.cmd` | Starts the tool without a console window. |
| `docs/autotype-window.png` | The image in this README. |

## Start the tool

Download or clone the repository. Then do one of these steps:

- Double-click `AutoType.cmd`.
- Or run this command in the repository folder:

  ```powershell
  powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\AutoType.ps1
  ```

## How to use

1. Paste the text into the text box.
2. To type only part of the text, highlight that part. The button changes to **Type selection**.
3. Set **Start delay** if 3 seconds is not sufficient.
4. Click **Type all** or **Type selection**.
5. Before the countdown ends, click into the target window at the position where the text must go.
6. Do not use the mouse or the keyboard until the status line shows **Done**.

The estimate line above the buttons always shows what the tool will type: **All text** or **Selection only**.

## Typing speed

A slow connection can lose key presses. If characters are lost, select a slower preset, or increase the delays.

| Setting | What it does |
| --- | --- |
| **Preset** | Fast, Normal, Slow, Very slow, or Custom. If you change a value yourself, the preset changes to Custom. |
| **Delay between keys** | The wait time after each character. |
| **Key hold time** | The time between key-down and key-up. A slow RDP link can drop keys that are released too fast. |
| **Pause after Enter** | An extra wait time after each line break, so the remote application can process the line. |
| **Pause every N characters for X ms** | An extra wait time after each group of N characters. Set N to 0 to turn it off. |

Preset values:

| Preset | Delay between keys | Key hold time | Pause after Enter | Pause every N characters |
| --- | --- | --- | --- | --- |
| Fast | 5 ms | 0 ms | 0 ms | Off |
| Normal (default) | 15 ms | 0 ms | 0 ms | Off |
| Slow | 50 ms | 10 ms | 300 ms | Off |
| Very slow | 120 ms | 25 ms | 1000 ms | 1000 ms after every 50 characters |

For RDP, start with **Normal**. Use **Slow** or **Very slow** on a slow or unstable connection.

## Typing modes

| Mode | How it works | When to use it |
| --- | --- | --- |
| **Keyboard (scan codes)** (default) | Sends real key presses with scan codes, as a physical keyboard does. | RDP sessions and VM consoles. The remote keyboard layout must be the same as the local keyboard layout. |
| **Unicode** | Sends each character directly, with no keyboard layout. | The local and remote keyboard layouts are different. Some RDP clients and VM consoles ignore Unicode input. |

In Keyboard mode, the tool corrects the letter case when Caps Lock is on. If a character is not on the local keyboard layout, the tool sends that character as Unicode.

The tool types a line break as Enter and a tab as Tab.

## Safety

- Typing stops if the focus moves to a different window. This keeps the text out of the wrong window.
- Typing stops when you click **Stop** or press **Esc**. In a full-screen RDP session, the RDP client can capture Esc. Use **Stop** in that case.
- Typing does not start if AutoType still has the focus when the countdown ends.
- After a stop, click **Resume** to continue from the stop position. Before you resume, delete any text in the target window that came out wrong.

## Security

- AutoType does not save the text to a file. The text stays in the memory of the AutoType process only.
- AutoType does not use the clipboard and does not connect to a network.
- The text box shows the text in clear. Take care if you type a password while other people can see your screen.

## Troubleshooting

| Problem | Cause and fix |
| --- | --- |
| Characters are lost. | The connection is too slow for the speed setting. Select **Slow** or **Very slow**, then use **Resume**. |
| Some symbols are wrong, for example `@` and `"` are swapped. | The remote keyboard layout is different from the local layout. Set the same layout on both sides, or use **Unicode** mode. |
| Nothing is typed in the remote session. | Make sure that the RDP window has the focus when the countdown ends. If Unicode mode is selected, change to Keyboard mode. |
| The status shows "Not started". | AutoType still had the focus when the countdown ended. Click into the target window during the countdown. |
| The status shows "Error after ...". | Read the error message. If you run the script from a PowerShell session, close that session and start the tool again with `AutoType.cmd`. |
| The script does not start because of the execution policy. | Use `AutoType.cmd`, which starts the script with `-ExecutionPolicy Bypass`. If a company policy blocks this, ask IT for help. |

## Author

KC, 1 December 2026.

Click **About** in the tool to see a short description of how the tool works.
