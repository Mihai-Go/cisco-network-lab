# 02 KVM host

Preparing the instance to run the routers: packages, the data volume, and a validation of the virtualization stack.

## Packages

```
sudo dnf install -y qemu-kvm libvirt virt-install qemu-img tcpdump wget unzip
sudo systemctl enable --now libvirtd
sudo usermod -aG libvirt,kvm rocky
```

## Data volume

VM disks live on the separate 300 GiB volume, so they can be snapshotted independently of the operating system. The volume is formatted as XFS and mounted at libvirt's image directory, using the UUID in `fstab` because NVMe device names on EC2 can change between boots. `nofail` keeps a missing volume from blocking boot.

```
sudo mkfs.xfs -L labdata /dev/nvme1n1
sudo mount /dev/nvme1n1 /var/lib/libvirt/images
UUID=$(sudo blkid -s UUID -o value /dev/nvme1n1)
echo "UUID=$UUID /var/lib/libvirt/images xfs defaults,nofail 0 2" | sudo tee -a /etc/fstab
sudo systemctl daemon-reload
sudo umount /var/lib/libvirt/images && sudo mount -a
sudo restorecon -Rv /var/lib/libvirt/images
```

`restorecon` gives the mount point the SELinux label that libvirt expects (`virt_image_t`), which avoids permission problems for the guests.

![Disk layout](images/01-host-lsblk.png)
*The 40 GiB root disk and the 300 GiB data volume mounted at `/var/lib/libvirt/images`.*

![Data volume usage](images/02-host-df.png)
*The data volume after the images and the routers were added.*

## Validation

```
sudo virt-host-validate qemu
```

![virt-host-validate output](images/03-host-virt-host-validate.png)
*Hardware virtualization (VMX), `/dev/kvm`, vhost-net and the cgroup controllers all pass. The two warnings concern PCI passthrough (IOMMU) and confidential computing, neither of which this lab uses.*

## Default network

libvirt's `default` network (192.168.122.0/24, NAT) carries router management traffic. It is set to start at boot:

```
sudo virsh net-autostart default
sudo virsh net-list --all
```

![Default network autostart](images/04-default-network-autostart.png)
*The `default` network is active and autostarted.*
