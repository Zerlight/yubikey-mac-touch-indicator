<p align="center">
  <img src="docs/macbook.png" width="790" alt="A MacBook displaying the YubiKey touch reminder on macOS">
</p>

# YubiKey Touch Indicator

A small macOS app that shows when your YubiKey is waiting for a touch. It works with OpenPGP operations such as signing a Git commit, even when GnuPG has already verified your PIN.

The panel appears above the active app, leaves the keyboard and mouse with that app, and fades away when the wait ends. The [indicator blinks every 400 ms](docs/indicator.gif) and stays lit when Reduce Motion is enabled.

## Build and run

Use macOS 13 or later with Xcode installed. The app uses only macOS frameworks.

```sh
git clone https://github.com/Zerlight/yubikey-mac-touch-indicator.git
cd yubikey-mac-touch-indicator
make install
open "$HOME/Applications/YubiKey Touch Indicator.app"
```

## Settings

Open the app in Finder to show settings. Choose **Register & Start** to begin monitoring and start automatically at login. If macOS asks for approval, choose **Open Login Items** and allow the app. Close the window to keep monitoring.

Choose **Top**, **Center** or **Bottom** and a **Small**, **Medium** or **Large** panel. Center follows the standard macOS alert position on the display under the pointer. **Preview** works before registration. English and Simplified Chinese follow the system language.

Once registered, the button changes to **Remove**. It stops monitoring and removes the login item while keeping your panel settings. Choose it before uninstalling. The running app also watches for moves to the Trash and requests removal automatically. If the app has already quit, it cannot handle that move.

## How detection works

The app checks for a connected Yubico USB device when the macOS smart card reader reports a waiting operation. It listens for the CryptoTokenKit `Time extension received` event through the system log. It leaves your existing GnuPG configuration and PIN entry app in place.

This signal depends on the macOS PC/SC reader. A slow smart card can produce the same event. Operations that bypass the system reader, including direct USB access, may not show a panel.

## Development

Run `make` to build the app in `.build/`. Run `make test` in a graphical login session to check login detection, event filtering, panel placement, preview behavior and dismissal.

## License

[GNU GPL version 2](LICENSE).
