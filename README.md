## iMXRT1062 Driver

A grblHAL driver for the NXP iMXRT1062 processor on a [Teensy 4.x board](https://www.pjrc.com/store/teensy40.html).

### Building the firmware

This is the ioSender build of the grblHAL driver. As it stands it builds the firmware for the T41U5XBB board with a Teensy 4.1.

1. Set up your computer. Paste one line. It gets the source into the folder `iMXRT1062` in your home folder, and installs Git, VS Code with its extensions, the compiler and everything else the build needs.

   Windows, in a Command Prompt or PowerShell window:

   ```
   powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/ioSenderCNC/iMXRT1062/HEAD/setup.ps1 | iex"
   ```

   macOS, Linux and Raspberry Pi (64-bit system), in a terminal:

   ```
   curl -fsSL https://raw.githubusercontent.com/ioSenderCNC/iMXRT1062/HEAD/setup.sh | sh
   ```

   A Mac with an Apple chip also needs Apple's Rosetta, because the Teensy compiler is an Intel program. Setup tells you if it is missing.

2. Build. Open the folder in VS Code and press Ctrl+Shift+B (Cmd+Shift+B on a Mac), or run this in the folder:

   | | |
   |---|---|
   | Windows | `powershell -ExecutionPolicy Bypass -File build.ps1` |
   | macOS, Linux | `./build.sh` |

   It shows where the firmware is when it is done: `build/grblHAL.hex`, unless you chose another machine.

3. Install it: open the file in the [Teensy Loader](https://www.pjrc.com/teensy/loader.html) and press the button on the Teensy. A board already running this firmware can be updated from ioSender instead, in Machine Setup.

Paste the line again whenever you like: it updates the source and fetches only the tools that are missing or out of date.

If you would rather clone it yourself, anywhere you like, run the setup script in the clone: `powershell -ExecutionPolicy Bypass -File setup.ps1` on Windows, `./setup.sh` elsewhere.

### Choosing the board and the options

Everything about a machine is in one file, `machines/<name>.ini`. The one that comes with the source, `mega-v.ini`, is the ioSender project's own router with a T41U5XBB board. To make one for your machine (on macOS and Linux start each line with `./build.sh`):

```
powershell -ExecutionPolicy Bypass -File build.ps1 -Boards
powershell -ExecutionPolicy Bypass -File build.ps1 -New mymachine -Board "T41U5XBB"
```

The first lists the boards. The second writes `machines/mymachine.ini` with every option that board has, each with a line about what it does. Take the `#` off the ones you want, then:

```
powershell -ExecutionPolicy Bypass -File build.ps1 -Machine mymachine
```

The build stops with the line number if an option is misspelt, the board cannot do it, or it needs another option. It remembers the machine, so from then on `build.ps1` by itself, or Ctrl+Shift+B, builds that one. The firmware goes in `build-mymachine/grblHAL.hex`.

Updates offered in ioSender are built from `mega-v.ini`. On any other machine, build your own update instead of installing one from there. ioSender refuses firmware for a different controller board, but it cannot tell two machines with the same board apart.

Our own changes to the source, and the grblHAL pull requests they belong to, are described in [`srw/README.md`](srw/README.md).

---

#### Networking plugin

The networking plugin is for Teensy 4.1 and needs the [teensy41_ethernet lwIP library](https://github.com/grblHAL/teensy41_ethernet), updated to lwIP 2.1.3 and configured for grblHAL.

#### SD card plugin

The SD card plugin needs the [uSDFS library](https://github.com/grblHAL/uSDFS), patched for bugs and configured for grblHAL.

---
#### Board maps:

|                                                                                                 |N_AXIS|Ganged&nbsp;axes<sup>1</sup>|Ethernet|EEPROM         |SD&nbsp;card|I2C Keypad|Encoders|Digital I/O|Analog I/O|
|-------------------------------------------------------------------------------------------------|------|----------------------------|--------|---------------|------------|----------|--------|-----------|----------|
|Generic                                                                                          | 3    |no                          |no      |yes<sup>2</sup>|yes         |yes       | -      | -         | -        |
|[BOARD_T40X101](https://github.com/phil-barrett/grbl-teensy-4) for Teensy 4.0                    |max 4 |max 1                       |no      |yes<sup>2</sup>|no          |yes       | max 1  | -         | -        |
|[BOARD_T41U5XBB](https://github.com/phil-barrett/grbl-teensy-4) for Teensy 4.1                   |max 5 |max 2                       |yes     |yes<sup>2</sup>|yes         |yes       | max 1  |4/3 or 1/3<sup>3</sup>|-|
|[BOARD_T41BB5X_PRO](https://github.com/phil-barrett/grbl-teensy-4) for Teensy 4.1                |max 5 |max 2                       |yes     |yes \(FRAM\)   |yes         |yes       | max 1  |4/3 or 1/3<sup>3</sup>|-|
|[BOARD_GRBLHAL2000](https://github.com/Expatria-Technologies/grblhal_2000_PrintNC) for Teensy 4.1|max 5 |max 2?                      |yes     |               |yes         |yes       |        |4/?        |          |

<sup>1</sup> Each enabled reduces N_AXIS with one. Currently the board map file must be edited to enable ganged/auto squared axes.  
<sup>2</sup> I<sup>2</sup>C EEPROM \(or FRAM\) is [optional](https://github.com/grblHAL/Plugin_EEPROM/blob/master/README.md) and must be added to the board. FRAM is recommended when the [Odometer plugin](https://github.com/grblHAL/Plugin_odometer/blob/master/README.md) is added to the build.  
<sup>3</sup> Number of digital input pins available is reduced when the [Encoder plugin](https://github.com/grblHAL/Plugin_encoder/blob/master/README.md) is added to the build.

---
2023-09-20

