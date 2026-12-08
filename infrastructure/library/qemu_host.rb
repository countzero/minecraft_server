# Checks the Windows host for what the QEMU VMs need before Vagrant starts one
# (docs/practice_environment.md → Setup on Windows), and finds what
# scripts/prepare_qemu_network.ps1 still has to set up.
module QemuHost

    # We are resolving QEMU from PATH once, so vagrant-qemu starts the binary
    # whose version was checked.
    def self.binary
        return Vagrant::Util::Which.which('qemu-system-x86_64')
    end

    # A binary Windows refuses to start, as Smart App Control does with an
    # unsigned build, counts as one without a version.
    def self.version(binary)
        output = IO.popen([binary, '--version'], &:read).to_s
        return output[/version (\d+\.\d+\.\d+)/, 1]
    rescue SystemCallError
        return nil
    end

    def self.missing_host_setup(requirements)
        missing = []

        qemu_binary = binary
        qemu_version = qemu_binary && version(qemu_binary)
        if qemu_version.nil? || Gem::Version.new(qemu_version) < Gem::Version.new(requirements[:qemu_minimum_version])
            missing << "QEMU #{requirements[:qemu_minimum_version]} or newer on PATH (found #{qemu_version || 'none'})"
        elsif !IO.popen([qemu_binary, '-accel', 'help'], &:read).to_s.lines.map(&:strip).include?('whpx')
            missing << "a QEMU built with the Windows Hypervisor Platform (whpx) at #{qemu_binary}"
        end

        missing << "the plugin vagrant-qemu #{requirements[:plugin_version]}" unless Vagrant.has_plugin?('vagrant-qemu', requirements[:plugin_version])
        missing << "qemu-img on PATH" unless Vagrant::Util::Which.which('qemu-img')
        return missing
    end

    # We are asking WMI rather than PowerShell, because this runs on every
    # `vagrant up` and a PowerShell start costs about a second.
    def self.missing_network(networks, share)
        require 'win32ole'

        cimv2 = WIN32OLE.connect('winmgmts://./root/StandardCimv2')
        missing = networks.reject do |network|
            cimv2.ExecQuery("SELECT InterfaceAlias FROM MSFT_NetIPAddress WHERE IPAddress = '#{network[:host_ip_v4_address]}'")
                .to_enum.any? { |address| address.InterfaceAlias == network[:tap_adapter] }
        end.map { |network| "the TAP adapter '#{network[:tap_adapter]}' with #{network[:host_ip_v4_address]}" }

        shares = WIN32OLE.connect('winmgmts://./root/Microsoft/Windows/SMB')
            .ExecQuery("SELECT Path FROM MSFT_SmbShare WHERE Name = '#{share[:name]}'")
        if !shares.to_enum.any? { |found| File.expand_path(found.Path).casecmp?(File.expand_path(share[:path])) }
            missing << "the SMB share '#{share[:name]}' of #{share[:path]}"
        end
        missing << "the share's credentials at #{share[:credential_path]}" unless File.exist?(share[:credential_path])
        return missing
    end

    # vagrant-qemu cannot tell on Windows whether the process in its pidfile is
    # still the VM's QEMU, so after a host reboot `vagrant halt` would kill
    # whatever process got that PID, another VM's QEMU included. We are
    # removing a pidfile unless its process is a QEMU whose command line names
    # that pidfile; a process whose command line Windows hides from us, as it
    # does for an elevated one, counts as the VM's QEMU.
    def self.remove_stale_pidfiles(project_directory)
        pidfiles = Dir.glob(File.join(project_directory, '.vagrant', 'machines', '*', 'qemu', '**', 'qemu.pid'))
        return if pidfiles.empty?

        require 'fileutils'
        require 'win32ole'

        cimv2 = WIN32OLE.connect('winmgmts://./root/cimv2')
        pidfiles.each do |pidfile|
            processes = cimv2.ExecQuery(
                "SELECT Name, CommandLine FROM Win32_Process WHERE ProcessId = #{File.read(pidfile).to_i}"
            ).to_enum.to_a
            token = '/' + pidfile.split('/').last(3).join('/')
            next if processes.any? do |process|
                next process.Name == 'qemu-system-x86_64.exe' if process.CommandLine.nil?

                process.CommandLine.tr('\\', '/').include?(token)
            end

            FileUtils.rm_f(pidfile)
        end
    end
end
