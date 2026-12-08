# We inherit from Vagrant::Errors::VagrantError so that Vagrant
# handles this error like other VagrantErrors but we override the
# VagrantError#initialize method to avoid i18n translations.
class MissingPublicKeyError < Vagrant::Errors::VagrantError
    def initialize(message = "No error message")
        error_message = "MissingPublicKeyError: #{message}"
        StandardError.instance_method(:initialize).bind(self).call(error_message)
    end
end

# The host's key is read at runtime, so no key and no user name is tracked.
public_key_location = File.join(Dir.home, '.ssh', 'id_ed25519.pub')

if (!File.exist?(public_key_location))
    raise MissingPublicKeyError.new(
        "File '#{public_key_location}' does not exist, aborting..."
    )
end

public_key = File.read(public_key_location).strip

authorize_public_key = <<-SHELL
    echo "Authorizing the host's public key in '/home/vagrant/.ssh/authorized_keys'..."
    grep --quiet --fixed-strings --line-regexp "#{public_key}" /home/vagrant/.ssh/authorized_keys ||
        echo "#{public_key}" >> /home/vagrant/.ssh/authorized_keys
SHELL

# QEMU numbers the release candidates of 11.2.0 as 11.1.90 and up; 11.2 is the
# first release that reboots a guest under the Windows Hypervisor Platform.
QEMU_REQUIREMENTS = {
    :qemu_minimum_version => '11.1.90',
    :plugin_version => '0.8.0',
}

TOOL_DIRECTORY = File.join(ENV.fetch('LOCALAPPDATA', ''), 'minecraft_server').tr('/', '\\')

# The controller mounts ../provisioning from this SMB share, as QEMU on Windows
# has no shared folder that writes back; scripts/prepare_qemu_network.ps1
# creates the share and its account and writes the account's credentials.
PROVISIONING_SHARE = {
    :name => 'minecraft-server-provisioning',
    :account => 'mc-provisioning',
    :path => File.expand_path('../provisioning', __dir__).tr('/', '\\'),
    :credential_path => File.join(TOOL_DIRECTORY, 'provisioning_share_credentials').tr('/', '\\'),
}

# Built by box/build_box.ps1 and published as a release asset
# (docs/version_control.md → Base Box Releases); a local build is tried first.
BOX = 'minecraft-server-debian-13-amd64-2026-12-08'
BOX_CHECKSUM = 'f6304271cfb8c38822e2198e39aa2dede1c444b2e5c47d15a14d00902471c685'
BOX_URLS = [
    File.expand_path("../../.local/boxes/#{BOX}.box", __dir__),
    "https://github.com/countzero/minecraft_server/releases/download/box-debian-13-amd64-2026-12-08/#{BOX}.box",
]

# Every VM gets a TAP adapter of its own, as QEMU on Windows has no host-only
# network. The host holds the VM's address plus 100 as its end of the link
# and routes to the VM. The MAC spells the VM's address, and SSH is forwarded
# on 127.0.0.2 at 40000 plus its last octet. Adapter names, addresses and ports
# must be unique among all QEMU VMs of the host.
MACHINE_CONFIGURATIONS = [
    {
        :name => 'minecraft-server-local',
        :network => {
            :ip_v4_address => '10.0.0.60',
            :host_ip_v4_address => '10.0.0.160',
            :tap_adapter => 'mc-local',
            :mac_address => '02:00:0a:00:00:3c',
            :forwarded_port => 40060,
        },
        :is_primary => false,
        :starts_on_vagrant_up => true,
        :cpus => 2,
        :memory => 6144,
        :shell_inline_provisioning => <<-SHELL,

            #{authorize_public_key}

            echo "Adding the controller's hostname to '/etc/hosts'..."
            grep --quiet 'minecraft-server-ansible.home.arpa' /etc/hosts ||
                echo "10.0.0.61 minecraft-server-ansible.home.arpa" >> /etc/hosts

        SHELL
    },
    {
        :name => 'minecraft-server-ansible',
        :network => {
            :ip_v4_address => '10.0.0.61',
            :host_ip_v4_address => '10.0.0.161',
            :tap_adapter => 'mc-ansible',
            :mac_address => '02:00:0a:00:00:3d',
            :forwarded_port => 40061,
        },
        :mounts_provisioning_share => true,
        :is_primary => true,
        :starts_on_vagrant_up => true,
        :cpus => 2,
        :memory => 1024,
        :shell_inline_provisioning => <<-SHELL,

            #{authorize_public_key}

            echo "Adding the target's hostname to '/etc/hosts'..."
            grep --quiet 'minecraft-server-local.home.arpa' /etc/hosts ||
                echo "10.0.0.60 minecraft-server-local.home.arpa" >> /etc/hosts

            echo "Installing 'ansible', 'python3-apt' and 'cifs-utils' of the current Debian distribution..."
            apt-get --allow-releaseinfo-change update && apt-get --yes install ansible python3-apt cifs-utils

            echo "Mounting the host's share of 'provisioning' at '/home/vagrant/provisioning'..."
            install --mode=0600 /dev/null /etc/provisioning_share_credentials
            printf '%s\\n' "${PROVISIONING_SHARE_CREDENTIALS}" > /etc/provisioning_share_credentials
            # A lazy unmount, as Ansible's SSH control sockets outlive the last
            # run inside the share for a minute.
            sed --in-place '\\#[[:space:]]/home/vagrant/provisioning[[:space:]]#d' /etc/fstab
            echo "${PROVISIONING_SHARE_FSTAB}" >> /etc/fstab
            mountpoint --quiet /home/vagrant/provisioning && umount --lazy /home/vagrant/provisioning
            mkdir --parents /home/vagrant/provisioning
            mount /home/vagrant/provisioning

            echo "Copying the SSH configuration file to '/home/vagrant/.ssh/config'..."
            install --owner=vagrant --group=vagrant --mode=644 /home/vagrant/provisioning/ssh.config /home/vagrant/.ssh/config

        SHELL
        :shell_inline_always => <<-SHELL.strip,
            echo "Provisioning all local hosts..." && cd ~/provisioning && time ansible-playbook ./playbook/site.yml
        SHELL
    },
]
