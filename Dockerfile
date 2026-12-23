FROM kalilinux/kali-rolling

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    live-build \
    debootstrap \
    squashfs-tools \
    zstd \
    xorriso \
    isolinux \
    syslinux \
    syslinux-common \
    syslinux-efi \
    grub-efi-amd64-bin \
    grub-pc-bin \
    mtools \
    dosfstools \
    ca-certificates \
    curl \
    gnupg \
    kali-archive-keyring \
    lsb-release \
    python3 \
    git \
    rsync \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build

ENTRYPOINT ["/build/scripts/build-iso.sh"]
