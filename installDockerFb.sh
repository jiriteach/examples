#!/bin/bash

# --- Configuration & Constants ---
set -e
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Ensure script is run as root
if [[ $EUID -ne 0 ]]; then
   echo ""
   echo -e "${RED}this script must be run as root${NC}"
   exit 1
fi

clear

echo ""
echo -e "${YELLOW}====================================================${NC}"
echo -e "${YELLOW}       Docker & Filebrowser Installation Script     ${NC}"
echo -e "${YELLOW}       -- Created by Jithen Singh                   ${NC}"
echo -e "${YELLOW}       -- V1.0                                      ${NC}"
echo -e "${YELLOW}====================================================${NC}"
echo ""

# --- Functions ---

install_docker() {
    echo -e "${GREEN}Step 1: Installing Docker ...${NC}"
    echo ""

    apt-get update -y
    apt-get install -y ca-certificates curl gnupg

    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg --yes
    chmod a+r /etc/apt/keyrings/docker.gpg

    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(. /etc/os-release && echo $VERSION_CODENAME) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null

    apt-get update -y
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    echo ""
    echo -e "${YELLOW}configuring Docker remote access via systemd overrides ...${NC}"
    echo ""

    mkdir -p /etc/systemd/system/docker.service.d
    cat <<EOF > /etc/systemd/system/docker.service.d/override.conf
[Service]
ExecStart=
ExecStart=/usr/bin/dockerd -H fd:// -H tcp://0.0.0.0:2375
EOF

    echo -e "${YELLOW}restarting Docker ...${NC}"
    echo ""

    systemctl daemon-reload
    systemctl restart docker
    
    echo ""
    echo -e "${YELLOW}running Docker smoketest ...${NC}"

    docker run --rm hello-world > /dev/null
    
    echo ""
    echo -e "${GREEN}Docker installed and tested - installation successfull${NC}"
}

install_filebrowser() {

    echo -e "${GREEN}Step 2: Installing Filebrowser Quantum ...${NC}"
    echo ""

    
    # Interactive Port Selection
    echo -e "${YELLOW} enter web GUI port for Filebrowser Quantum (default: 8088):${NC}"
    read -r USER_PORT
    PORT=${USER_PORT:-8088}
    echo ""

    # Architecture check
    ARCH=$(dpkg --print-architecture)
    if [ "$ARCH" != "amd64" ]; then
        echo -e "${YELLOW}warning: architecture is not amd64 - proceeding with amd64 binary${NC}"
    fi

    echo -e "${YELLOW}downloading and installing Filebrowser Quantum ...${NC}"
    echo ""

    # Download and install binary
    curl -LO https://github.com/gtsteffaniak/filebrowser/releases/latest/download/linux-amd64-filebrowser
    chmod +x linux-amd64-filebrowser
    mv linux-amd64-filebrowser /usr/local/bin/filebrowser

    echo -e "${YELLOW}configuring Filebrowser Quantum ...${NC}"
    echo ""

    # Prepare directories
    mkdir -p /srv/files
    chown -R root:root /srv/files
    mkdir -p /etc/filebrowser

    # Create updated configuration
    cat <<EOF > /etc/filebrowser/config.yaml
http:
  port: ${PORT}
server:
  sources:
    - path: "/"
      name: "/"
      config:
        defaultEnabled: true
        defaultUserScope: "/"
auth:
  methods:
    password:
      enabled: true
      adminUsername: administrator
EOF

    # Create Systemd Service with WorkingDirectory
    cat <<EOF > /etc/systemd/system/filebrowser.service
[Unit]
Description=FileBrowser Quantum
After=network.target

[Service]
Type=simple
WorkingDirectory=/etc/filebrowser
ExecStart=/usr/local/bin/filebrowser -c /etc/filebrowser/config.yaml
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable filebrowser
    systemctl restart filebrowser

    echo ""
    echo -e "${YELLOW}waiting for Filebrowser Quantum to initialize ...${NC}"
    sleep 3
    echo ""

    # Retrieve and present the initial password
    RAW_LOG=$(journalctl -u filebrowser -n 100 | grep "Generated initial admin password" | tail -n 1)
    if [ -n "$RAW_LOG" ]; then
        PASSWORD=$(journalctl -u filebrowser -n 100 | grep "Generated initial admin password" | tail -n 1 | awk '{print $NF}')
        echo -e "${YELLOW}====================================================${NC}"
        echo -e "${YELLOW}                                                         "
        echo -e "${GREEN}    Filebrowser Quantum - running ...${NC}                "
        echo -e "${YELLOW}   -- URL: http://${HOSTNAME}:${PORT}${NC}               "
        echo -e "${YELLOW}   -- User: administrator${NC}                           "
        echo -e "${YELLOW}   -- Password: ${GREEN}${PASSWORD}${NC}                 "
        echo -e "${YELLOW}                                                         "
        echo -e "${YELLOW}====================================================${NC}"
    else
        echo -e "${RED}could not find initial password. If needed - check logs manually: journalctl -u filebrowser -n 100${NC}"
    fi

    echo ""
}

# --- Main Menu ---

echo "Select option to install:"
options=("Install Docker" "Install Filebrowser Quantum" "Install Both (Bundle)" "Exit")
select opt in "${options[@]}"; do
    case $opt in
        "Install Docker")
            install_docker
            break
            ;;
        "Install Filebrowser Quantum")
            install_filebrowser
            break
            ;;
        "Install Both (Bundle)")
            install_docker
            install_filebrowser
            break
            ;;
        "Exit")
            echo "Exiting."
            exit 0
            ;;
        *) echo "Invalid option $REPLY. Please choose a valid option.";;
    esac
done

echo ""
echo -e "${GREEN}====================================================${NC}"
echo -e "${GREEN}          Installation Complete!                  ${NC}"
echo -e "${GREEN}====================================================${NC}"
echo ""