# autodark

Switches macOS between light and dark mode based on the ambient light
sensor, with a menu bar item to pause it.

autodark reads the built-in ambient light sensor every `interval` seconds.
When the reading stays below `darkBelow` lux for `confirm` readings in a row,
it turns dark mode on. When it stays above `lightAbove` lux, it turns dark
mode off. Between the two thresholds nothing changes, so the theme doesn't
flicker near a single cutoff.

## Requirements

- macOS 14 or later on a Mac with a built-in ambient light sensor: MacBooks
  and iMacs.
  Mac minis, Mac Studios and Mac Pros have no sensor; autodark exits with
  `no ambient light sensor found`. An external display's sensor isn't used.
- Apple silicon (`aarch64-darwin`). Tested on an M3 Pro MacBook Pro. Intel
  Macs aren't supported: nixpkgs 26.11 dropped `x86_64-darwin`.

## Private Apple APIs

autodark reads the sensor through `IOHIDEventSystemClient`, a private API in
IOKit with no public headers. Apple can change or remove it in any macOS
update, and an app that uses it cannot ship on the Mac App Store. If a macOS
update breaks it, autodark will most likely stop finding the sensor or read
nonsense values.

The theme is switched with `osascript` through System Events. The first
switch triggers a macOS Automation prompt asking to let autodark control
System Events. The app is only ad-hoc signed, so macOS may ask again after
an update that changes the binary.

## Download

Download `autodark.zip` from the
[latest release](https://github.com/jackrhoa/autodark/releases/latest), unzip
it, and move `autodark.app` to `/Applications`.

The app isn't notarized, so macOS blocks it on first open. Either clear the
quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/autodark.app
```

or try to open it once, then click **Open Anyway** in
**System Settings > Privacy & Security**.

Without Nix, change settings with `defaults write com.jackrhoa.autodark`
using the keys `DarkBelow`, `LightAbove`, `Interval`, `Confirm` and
`LogFile`, then quit and reopen autodark.

## Installation with Nix

Add the flake as an input and import the nix-darwin module:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.11";
    nix-darwin.url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
    autodark = {
      url = "github:jackrhoa/autodark";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nix-darwin, autodark, ... }: {
    darwinConfigurations.my-mac = nix-darwin.lib.darwinSystem {
      modules = [
        autodark.darwinModules.default
        {
          services.autodark = {
            enable = true;
            darkBelow = 3;
            lightAbove = 8;
          };
        }
      ];
    };
  };
}
```

This installs `autodark.app` into `/Applications/Nix Apps` and `autodark`
into your `PATH`, and writes the settings below to the
`com.jackrhoa.autodark` defaults domain.

After the first `darwin-rebuild switch`, open autodark once from Spotlight or
`/Applications/Nix Apps`. On its first launch it adds itself to
**System Settings > General > Login Items & Extensions > Open at Login**, so
it starts at every login from then on. Later rebuilds restart it if it's
running, so new versions and settings take effect right away.

The flake also provides `packages.<system>.autodark` and
`overlays.default`, which adds `pkgs.autodark`.

## Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `services.autodark.enable` | bool | `false` | Install autodark and manage its settings. |
| `services.autodark.package` | package | this flake's `autodark` | Package to install. |
| `services.autodark.darkBelow` | number | `15` | Switch to dark mode below this many lux. |
| `services.autodark.lightAbove` | number | `40` | Switch to light mode above this many lux. Must be greater than `darkBelow`. |
| `services.autodark.interval` | number | `0.5` | Seconds between sensor readings. |
| `services.autodark.confirm` | positive int | `2` | Consecutive readings past a threshold before switching. |
| `services.autodark.logFile` | string | `/tmp/autodark.log` | Where output goes when autodark isn't run from a terminal. |

To pick thresholds, run `autodark -n` and watch the lux values in your usual
lighting.

## Menu bar

autodark shows an icon in the menu bar:

- **Ambient light**: the current sensor reading.
- **Automatic Dark Mode**: checked while autodark is switching the theme.
  Uncheck it to pause and set the theme yourself. The icon changes to a
  pause symbol while paused.
- **Start at Login**: whether autodark opens at login. It uses
  `SMAppService`, the same mechanism as the Login Items list in System
  Settings, and is turned on the first time autodark runs.
- **Quit autodark**: quits until you open it again or log in.

The paused state is kept across restarts and logins. It is stored in the
`com.jackrhoa.autodark` defaults domain, so it can also be set from a
terminal:

```sh
defaults write com.jackrhoa.autodark Paused -bool true
defaults write com.jackrhoa.autodark Paused -bool false
```

Threshold settings are read at launch. If you change them with `defaults`
instead of through Nix, quit and reopen autodark.

## Command line

```
autodark [-d dark_below_lux] [-l light_above_lux] [-i interval_sec] [-c confirm_samples] [-n]
```

Flags override the settings in the defaults domain. `-n` is a dry run: it
prints every reading and the decision it would make, without changing the
theme. Start at Login is only offered when running as `autodark.app`.

To try it without installing:

```sh
nix run github:jackrhoa/autodark -- -n
```
