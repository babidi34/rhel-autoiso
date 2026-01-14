# Dockerfile to build RHEL/Alma/Rocky ISOs from any OS
FROM fedora:latest

RUN dnf install -y \
    lorax \
    pykickstart \
    curl \
    wget \
    coreutils \
    && dnf clean all

WORKDIR /workspace

ENTRYPOINT ["/workspace/scripts/build_iso.sh"]
