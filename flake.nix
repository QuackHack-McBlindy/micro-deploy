{
  description = "Streamlined ESP32 deployments using rustup and espflash inside a container";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
      in
      {
        apps.default = {
          type = "app";
          program = "${pkgs.writeShellScriptBin "micro-deploy" ''
            set -euo pipefail

            if [ $# -lt 3 ]; then
              echo "Usage: nix run . -- <PROJECT_SOURCE> <ENV_FILE> <SERIAL_PORT>"
              echo "PROJECT_SOURCE: local path, Git URL, or empty string for new project"
              echo "ENV_FILE: path to .env file with WIFI_SSID and WIFI_PASSWORD"
              echo "SERIAL_PORT: e.g., /dev/ttyUSB0"
              exit 1
            fi

            PROJECT_SOURCE="$1"
            ENV_FILE="$2"
            SERIAL_PORT="$3"
            shift 3

            if [ ! -f "$ENV_FILE" ]; then
              echo "Error: env file '$ENV_FILE' not found."
              exit 1
            fi

            set -a
            source "$ENV_FILE"
            set +a

            : "''${WIFI_SSID:?WIFI_SSID not set in env file}"
            : "''${WIFI_PASSWORD:?WIFI_PASSWORD not set in env file}"

            NEW_PROJECT=false
            if [ -z "$PROJECT_SOURCE" ]; then
              NEW_PROJECT=true
              PROJECT_DIR="$(mktemp -d -t micro-deploy-XXXXXX)"
              
            elif [[ "$PROJECT_SOURCE" =~ ^https?:// ]]; then
              PROJECT_DIR="$(mktemp -d -t micro-deploy-XXXXXX)"
              echo "Cloning $PROJECT_SOURCE into $PROJECT_DIR"
              git clone "$PROJECT_SOURCE" "$PROJECT_DIR"
            else
              if [ ! -d "$PROJECT_SOURCE" ]; then
                echo "Error: directory '$PROJECT_SOURCE' does not exist."
                exit 1
              fi
              PROJECT_DIR="$(realpath "$PROJECT_SOURCE")"
            fi

            WORKDIR="$(mktemp -d -t micro-deploy-compose-XXXXXX)"
            trap 'rm -rf "$WORKDIR"' EXIT


            cat > "$WORKDIR/Dockerfile" <<'EOF'
            FROM rust:1.84-slim

            ARG DEVICE=.

            RUN apt-get update && apt-get install -y \
                pkg-config \
                curl \
                perl \
                libasound2-dev \
                libssl-dev \
                cmake \
                clang \
                usbutils \
                git \
                nano \
                && rm -rf /var/lib/apt/lists/*

            ENV CMAKE_POLICY_VERSION_MINIMUM=3.5

            WORKDIR /app

            RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs/ | sh -s -- -y
            RUN cargo +stable install espup --locked
            RUN espup install
            RUN echo "source /root/export-esp.sh" >> /root/.bashrc

            RUN cargo +stable install esp-generate
            RUN cargo +stable install esp-config

            RUN cargo install cargo-binstall --locked
            RUN cargo binstall espflash

            ENV LIBCLANG_PATH="/usr/local/rustup/toolchains/esp/xtensa-esp32-elf-clang/esp-20.1.1_20250829/esp-clang/lib"
            ENV PATH="/usr/local/rustup/toolchains/esp/xtensa-esp-elf/esp-15.2.0_20250920/xtensa-esp-elf/bin:$PATH"

            CMD ["/bin/bash"]                       
            EOF
            
            cat > "$WORKDIR/docker-compose.yml" <<EOF
            services:
              esp-dev:
                build:
                  context: .
                  dockerfile: Dockerfile
                image: esp-dev:latest
                container_name: esp-dev-\''${PROJECT_NAME:-project}
                volumes:
                  - \''${PROJECT_DIR}:/app
                devices:
                  - \''${DEVICE}:/\''${DEVICE}
                environment:
                  - WIFI_SSID=\''${WIFI_SSID}
                  - WIFI_PASSWORD=\''${WIFI_PASSWORD}
                stdin_open: true
                tty: true
            EOF

            
            export PROJECT_DIR
            export DEVICE="$SERIAL_PORT"
            export WIFI_SSID
            export WIFI_PASSWORD
            export SERVICE_NAME="esp-dev"

            cd "$WORKDIR"

            if [ ! -f docker-compose.yml ] && [ ! -f docker-compose.yaml ]; then
              echo "Error: docker-compose.yml not found in flake root."
              exit 1
            fi

            echo "Building Docker image..."
            docker compose build

            echo "Starting container..."
            docker compose up -d "$SERVICE_NAME"

            if [ "$NEW_PROJECT" = true ]; then
              docker compose exec -T "$SERVICE_NAME" bash -c "source /root/export-esp.sh && esp-generate"
            else
              echo "Building and flashing..."
              docker compose exec -T "$SERVICE_NAME" bash -c "source /root/export-esp.sh && WIFI_SSID='$WIFI_SSID' WIFI_PASSWORD='$WIFI_PASSWORD' cargo run --release"
            fi
          ''}/bin/micro-deploy";
        };
        
      });}
