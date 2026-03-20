# **micro-deploy**

`micro-deploy` a one-go `nix run` command for developing, building and flashing your ESP32 microcontrollers in Rust using rustup, espflash and docker.  


- **PROJECT_SOURCE** – `./my-project` or `https://github.com/user/repo.git`  or ``  
- **ENV_FILE** – path to a .env file containing: `WIFI_SSID=MyWiFi` and `WIFI_PASSWORD=myPass`  
- **SERIAL_PORT** – e.g., `/dev/ttyUSB0` or `/dev/ttyACM0`  


### **Examples**

**Start developing a new project**

```bash
nix run github:QUackHack-McBlindy/micro-deploy#.
```

**Flash a remote Git project**

```bash
nix run github:QUackHack-McBlindy/micro-deploy -- \
  https://github.com/QUackHack-McBlindy/ESP32-S3-BOX-3-rs \
  ~/wifi.env \
  /dev/ttyACM0
```

**Build and flash an existing local project**

```bash
nix run github:QUackHack-McBlindy/micro-deploy -- \
  ./ESP32-S3-BOX-3-rs \
  ~/wifi.env \
  /dev/ttyACM0
```

### **License**

<br>

**MIT**

