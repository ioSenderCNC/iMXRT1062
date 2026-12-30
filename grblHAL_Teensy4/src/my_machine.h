// The options are not here any more. They are in one file for each machine: machines/<name>.ini.
// To start one for your own machine:  build.ps1 -New mymachine -Board "T41U5XBB"
//
// scripts/machine.py turns that file into machine.h, which every source file gets. This file stays so
// that a change to it in grblHAL shows up as a conflict when merging: a new option there is a new line
// in the table in machine.py.

#error "The options are in machines/<name>.ini. Build with build.ps1 or PlatformIO, not with my_machine.h."
