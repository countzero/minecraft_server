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

# The host adapter that carries the home network, so a phone can reach the
# target. MINECRAFT_SERVER_BRIDGE overrides the detection, which takes the first
# adapter that is up and has an address other than a link-local one.
def detect_bridge_adapter
    return ENV['MINECRAFT_SERVER_BRIDGE'] if ENV['MINECRAFT_SERVER_BRIDGE']

    vboxmanage = File.join(ENV.fetch('VBOX_MSI_INSTALL_PATH', ''), 'VBoxManage')
    adapters = IO.popen([vboxmanage, 'list', 'bridgedifs'], &:read).split(/\r?\n\r?\n/)
    adapter = adapters.find do |block|
        block =~ /^Status:\s+Up$/ &&
            block =~ /^IPAddress:\s+(\d+\.\d+\.\d+\.\d+)$/ &&
            !$1.start_with?('169.254.', '0.')
    end
    adapter && adapter[/^Name:\s+(.+)$/, 1].strip
end

# The base box leaves GRUB's install device empty, which fails every upgrade of
# grub-pc and with it the first apt dist-upgrade.
select_grub_install_device = <<-SHELL
    echo "Selecting '/dev/sda' as GRUB's install device..."
    echo "grub-pc grub-pc/install_devices multiselect /dev/sda" | debconf-set-selections
    DEBIAN_FRONTEND=noninteractive dpkg --configure --pending
SHELL

BOX = 'bento/debian-13'
BOX_VERSION = '202510.26.0'

# The target comes first: Vagrant starts the machines in definition order, and
# the controller's provisioner needs the target up.
MACHINE_CONFIGURATIONS = [
    {
        :name => 'minecraft-server-local',
        :box => BOX,
        :box_version => BOX_VERSION,
        :box_architecture => 'amd64',
        :ip_v4_addresses => ['10.0.0.60'],
        :is_bridged => true,
        :is_primary => false,
        :starts_on_vagrant_up => true,
        :cpus => 2,
        :memory => 6144,
        :shell_inline_provisioning => <<-SHELL,

            #{authorize_public_key}

            #{select_grub_install_device}

            echo "Adding the controller's hostname to '/etc/hosts'..."
            grep --quiet 'minecraft-server-ansible.home.arpa' /etc/hosts ||
                echo "10.0.0.61 minecraft-server-ansible.home.arpa" >> /etc/hosts

        SHELL
    },
    {
        :name => 'minecraft-server-ansible',
        :box => BOX,
        :box_version => BOX_VERSION,
        :box_architecture => 'amd64',
        :ip_v4_addresses => ['10.0.0.61'],
        :synced_folders => [
            {
                :host => './provisioning',
                :guest => '/home/vagrant/provisioning',
            },
        ],
        :is_primary => true,
        :starts_on_vagrant_up => true,
        :cpus => 2,
        :memory => 1024,
        :shell_inline_provisioning => <<-SHELL,

            #{authorize_public_key}

            #{select_grub_install_device}

            echo "Adding the target's hostname to '/etc/hosts'..."
            grep --quiet 'minecraft-server-local.home.arpa' /etc/hosts ||
                echo "10.0.0.60 minecraft-server-local.home.arpa" >> /etc/hosts

            echo "Copying the SSH configuration file to '/home/vagrant/.ssh/config'..."
            install --owner=vagrant --group=vagrant --mode=644 /home/vagrant/provisioning/ssh.config /home/vagrant/.ssh/config

            echo "Installing 'ansible' and 'python3-apt' of the current Debian distribution..."
            apt-get --allow-releaseinfo-change update && apt-get --yes install ansible python3-apt

        SHELL
        :shell_inline_always => <<-SHELL.strip,
            echo "Provisioning all local hosts..." && cd ~/provisioning && time ansible-playbook ./playbook/site.yml
        SHELL
    },
]
