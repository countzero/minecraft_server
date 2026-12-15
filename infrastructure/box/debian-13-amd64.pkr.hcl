#
# The base box of the practice VMs: Debian 13 from the netinst image, installed
# with the answers the box's stick gets as well (http/shared.cfg), built under
# QEMU with the Windows Hypervisor Platform. build_box.ps1 runs it and packs the
# box.
#
# @see https://developer.hashicorp.com/packer/integrations/hashicorp/qemu/latest/components/builder/qemu
#

packer {
  required_plugins {
    qemu = {
      source  = "github.com/hashicorp/qemu"
      version = "= 1.1.8"
    }
  }
}

# Debian moves a point release from release/ to archive/ once its successor is
# out, so the archive is the second source of the same image.
variable "iso_urls" {
  type = list(string)
  default = [
    "https://cdimage.debian.org/cdimage/release/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso",
    "https://cdimage.debian.org/cdimage/archive/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso",
  ]
}

variable "iso_checksum" {
  type    = string
  default = "sha256:3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e"
}

variable "vagrant_public_keys_file" {
  type        = string
  description = "A file with the insecure public keys of the Vagrant that will start the box"
}

variable "output_directory" {
  type = string
}

source "qemu" "debian" {
  iso_urls     = var.iso_urls
  iso_checksum = var.iso_checksum

  accelerator  = "whpx"
  machine_type = "pc"
  cpu_model    = "host"
  cpus         = 4
  memory       = 2048
  headless     = true

  # The disk is a virtio device, /dev/vda, as in the Vagrantfile. It is thrown
  # away after packing, so the build skips the guest's flushes.
  disk_size          = "65536M"
  disk_interface     = "virtio"
  disk_cache         = "unsafe"
  disk_discard       = "unmap"
  disk_detect_zeroes = "unmap"
  format             = "qcow2"
  net_device         = "virtio-net"

  # The build logs in with the password vagrant, so its SSH forward and the
  # preseed's HTTP server listen on the host's loopback only; the guest reaches
  # the HTTP server as 10.0.2.2.
  qemuargs = [
    ["-netdev", "user,id=user.0,hostfwd=tcp:127.0.0.1:{{ .SSHHostPort }}-:22"],
  ]
  http_directory    = "http"
  http_bind_address = "127.0.0.1"

  boot_wait = "10s"
  boot_command = [
    "<esc><wait>",
    "auto preseed/url=http://10.0.2.2:{{ .HTTPPort }}/preseed.cfg<enter>",
  ]

  ssh_username     = "vagrant"
  ssh_password     = "vagrant"
  ssh_timeout      = "60m"
  shutdown_command = "echo 'vagrant' | sudo -S /sbin/shutdown -hP now"

  vm_name          = "box.img"
  output_directory = var.output_directory
}

build {
  sources = ["source.qemu.debian"]

  provisioner "file" {
    source      = var.vagrant_public_keys_file
    destination = "/tmp/vagrant_public_keys"
  }

  provisioner "shell" {
    execute_command = "echo 'vagrant' | {{ .Vars }} sudo -E -S bash -eu '{{ .Path }}'"
    scripts = [
      "scripts/vagrant.sh",
      "scripts/networking.sh",
      "scripts/cleanup.sh",
    ]
  }
}
