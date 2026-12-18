# autodark

Switches macOS between light and dark mode based on the ambient light
sensor, with a menu bar item to pause it.

autodark reads the built-in ambient light sensor every `interval` seconds.
When the reading stays below `darkBelow` lux for `confirm` readings in a row,
it turns dark mode on. When it stays above `lightAbove` lux, it turns dark
mode off. Between the two thresholds nothing changes, so the theme doesn't
flicker near a single cutoff.

## Requirements

- macOS on a Mac with a built-in ambient light sensor: MacBooks and iMacs.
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
System Events. Because Nix store paths change on every rebuild, macOS may
ask again after an update.

## Installation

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

This installs `autodark` and runs it as a launchd user agent at login.

The flake also provides `packages.<system>.autodark` and
`overlays.default`, which adds `pkgs.autodark`.

## Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `services.autodark.enable` | bool | `false` | Run autodark as a launchd user agent. |
| `services.autodark.package` | package | this flake's `autodark` | Package to run. |
| `services.autodark.darkBelow` | number | `15` | Switch to dark mode below this many lux. |
| `services.autodark.lightAbove` | number | `40` | Switch to light mode above this many lux. Must be greater than `darkBelow`. |
| `services.autodark.interval` | number | `0.5` | Seconds between sensor readings. |
| `services.autodark.confirm` | positive int | `2` | Consecutive readings past a threshold before switching. |
| `services.autodark.logFile` | string | `/tmp/autodark.log` | Where the agent's output goes. |

To pick thresholds, run `autodark -n` and watch the lux values in your usual
lighting.

## Menu bar

autodark shows an icon in the menu bar:

- **Ambient light**: the current sensor reading.
- **Automatic Dark Mode**: checked while autodark is switching the theme.
  Uncheck it to pause and set the theme yourself. The icon changes to a
  pause symbol while paused.
- **Quit autodark**: stops the agent until the next login.

The paused state is kept across restarts and logins. It is stored in the
`com.jackrhoa.autodark` defaults domain, so it can also be set from a
terminal:

```sh
defaults write com.jackrhoa.autodark Paused -bool true
defaults write com.jackrhoa.autodark Paused -bool false
```

## Command line

```
autodark [-d dark_below_lux] [-l light_above_lux] [-i interval_sec] [-c confirm_samples] [-n]
```

`-n` is a dry run: it prints every reading and the decision it would make,
without changing the theme.

To try it without installing:

```sh
nix run github:jackrhoa/autodark -- -n
```
