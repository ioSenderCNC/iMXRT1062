#!/usr/bin/env python3
"""Tests for machine.py: python3 scripts/test_machine.py"""

import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import machine

T41 = 'board = T41U5XBB\n'


class MachineFile(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)

    def load(self, text):
        path = os.path.join(self.folder.name, 'm.ini')
        with open(path, 'w', encoding='utf-8') as f:
            f.write(text)
        return machine.Machine('m', path)

    def defines(self, text):
        m = self.load(text)
        self.assertEqual(m.problems, [])
        return dict(m.defines)

    def refused(self, text, *words):
        problems = '\n'.join(self.load(text).problems)
        self.assertTrue(problems, 'was accepted: ' + text)
        for w in words:
            self.assertIn(w, problems)

    def test_board_names_are_forgiving(self):
        self.assertIn('BOARD_T41BB5X_PRO', self.defines('Board = t41bb5x pro'))
        self.assertIn('BOARD_GRBLHAL2000', self.defines('board = GRBLHAL2000 PrintNC'))
        self.assertIn('BOARD_CNC_BOOSTERPACK', self.defines('board = BOARD_CNC_BOOSTERPACK'))

    def test_unknown_board(self):
        self.refused('board = T41U5XB', "Did you mean 'T41U5XBB'")
        self.refused('axes = 3', 'board is missing')

    def test_which_teensy(self):
        self.assertEqual(self.load(T41).env, 'teensy41')
        self.assertEqual(self.load('board = T40X101').env, 'teensy40')
        self.assertEqual(self.load('board = BOARD_MY_MACHINE\nteensy = teensy40').env, 'teensy40')
        self.refused(T41 + 'teensy = teensy36', 'teensy40 or teensy41')

    def test_misspelt_option(self):
        self.refused(T41 + 'toolseter = yes', 'line 2', "Did you mean 'toolsetter'")
        self.refused(T41 + 'DEFAULT_HOMING_ENABEL = 1', 'Did you mean DEFAULT_HOMING_ENABLE')

    def test_set_twice(self):
        self.refused(T41 + 'axes = 3\naxes = 4', 'line 3', 'twice')
        self.refused(T41 + 'N_AXIS = 4', 'use  axes')
        self.refused(T41 + 'Y_GANGED = 1', 'use  ganged')
        self.refused(T41 + 'SPINDLE1_ENABLE = 11', 'use  spindle')
        self.refused(T41 + 'ETHERNET_ENABLE = 1', 'use  network')

    def test_wrong_values(self):
        self.refused(T41 + 'toolsetter = maybe', 'yes or no')
        self.refused(T41 + 'axes = 9', '3 to 8')
        self.refused(T41 + 'axes = two', 'whole number')
        self.refused(T41 + 'steps-per-mm = 400 400', '2 numbers for 3 axes')
        self.refused(T41 + 'spindle = PWM9', 'no spindle called')
        self.refused(T41 + 'axes', 'name = value')
        self.refused(T41 + 'axes =', 'no value')

    def test_more_motors_than_the_board_drives(self):
        self.assertEqual(self.defines(T41 + 'axes = 4\nganged = Y')['N_AXIS'], 4)
        self.refused(T41 + 'axes = 5\nganged = Y', 'need 6 motors', 'drives 5')

    def test_auto_square_gangs_the_axis(self):
        d = self.defines(T41 + 'auto-square = Y')
        self.assertEqual((d['Y_GANGED'], d['Y_AUTO_SQUARE']), (1, 1))
        self.refused(T41 + 'ganged-max-limit = X', 'not ganged')
        self.refused(T41 + 'auto-square = Y\nganged-max-limit = Y', 'squares itself')

    def test_what_the_board_lacks(self):
        self.refused(T41 + 'spindle-sync = yes', 'no support for spindle-sync')
        self.refused('board = E5XMCS_T41\neeprom = 16', 'no support for eeprom')
        self.refused('board = T40X101\nnetwork = ethernet', 'no support for network')
        self.refused('board = T40X101\nsd-card = yes', 'no support for sd-card')
        self.refused(T41 + 'network = wifi', "ethernet or no, not 'wifi'")

    def test_what_needs_what(self):
        self.refused(T41 + 'mdns = yes', 'also needs network')
        self.refused(T41 + 'network = ethernet\nhttp = yes', 'sd-card or flash-files')
        self.refused(T41 + 'network = ethernet\nsd-card = yes\nwebdav = yes', 'also needs http')
        self.refused('board = T41BB5X Pro\nencoder = yes\nspindle-sync = yes', 'same pins')

    def test_network(self):
        d = self.defines(T41 + 'network = ethernet\nsd-card = yes\nhostname = router')
        self.assertEqual((d['ETHERNET_ENABLE'], d['TELNET_ENABLE'], d['WEBSOCKET_ENABLE'], d['FTP_ENABLE']), (1, 1, 1, 1))
        self.assertEqual(d['NETWORK_HOSTNAME'], '"router"')
        self.assertNotIn('TELNET_ENABLE', self.defines(T41))
        self.assertEqual(self.defines(T41 + 'network = ethernet\ntelnet = no')['TELNET_ENABLE'], 0)

    def test_comments(self):
        d = self.defines('# note\n[Part]\nboard = T41U5XBB   # mine\naxes = 4 ; four\n')
        self.assertEqual(d['N_AXIS'], 4)

    def test_every_machine_file_in_the_repo(self):
        for name in os.listdir(machine.MACHINES):
            if name.endswith('.ini'):
                self.assertEqual(machine.Machine(name, os.path.join(machine.MACHINES, name)).problems, [], name)

    def test_new_file_for_every_board(self):
        machine.MACHINES, keep = self.folder.name, machine.MACHINES
        self.addCleanup(setattr, machine, 'MACHINES', keep)
        for i, b in enumerate(machine.load_boards()):
            machine.new('b%d' % i, b.name)
            path = machine.machine_path('b%d' % i)
            self.assertEqual(machine.Machine('b', path).problems, [], b.name)
            # Every option it offers is one that can be turned on: only real combinations may be refused.
            with open(path, encoding='utf-8') as f:
                for line in f:
                    if line.startswith('#') and ' = ' in line and line[1] != ' ':
                        found = self.load('board = %s\n%s' % (b.name, line[1:])).problems
                        self.assertFalse([p for p in found if 'no support' in p or 'no option' in p or 'not in the firmware' in p], (b.name, line))


if __name__ == '__main__':
    unittest.main(buffer=True)
