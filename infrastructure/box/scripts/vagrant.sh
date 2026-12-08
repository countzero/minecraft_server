#!/usr/bin/env bash
#
# Lets Vagrant log in: its insecure public keys, which Vagrant replaces at the
# first `vagrant up`, and sudo without a password, as every Vagrant box has.
# The keys come from the Vagrant that runs the build (build_box.ps1).
#
set -euo pipefail

install --directory --owner=vagrant --group=vagrant --mode=0700 /home/vagrant/.ssh
install --owner=vagrant --group=vagrant --mode=0600 /tmp/vagrant_public_keys /home/vagrant/.ssh/authorized_keys
rm /tmp/vagrant_public_keys

printf 'vagrant ALL=(ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/vagrant
chmod 0440 /etc/sudoers.d/vagrant
visudo --check --file=/etc/sudoers.d/vagrant
