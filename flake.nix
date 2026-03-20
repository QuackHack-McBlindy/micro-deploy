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

            cd "$(dirname ''${BASH_SOURCE[0]})/.."

            export PROJECT_DIR
            export DEVICE="$SERIAL_PORT"
            export WIFI_SSID
            export WIFI_PASSWORD
            export SERVICE_NAME="esp-dev"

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
