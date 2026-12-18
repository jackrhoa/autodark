{ config, lib, pkgs, ... }:

let
  cfg = config.services.autodark;
  user = config.system.primaryUser;
  appPath = "/Applications/Nix Apps/autodark.app";
in
{
  options.services.autodark = {
    enable = lib.mkEnableOption "autodark, automatic dark mode driven by the ambient light sensor";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalMD "the `autodark` package from this flake";
      description = "The autodark package to install.";
    };

    darkBelow = lib.mkOption {
      type = lib.types.number;
      default = 15;
      description = "Switch to dark mode when ambient light falls below this many lux.";
    };

    lightAbove = lib.mkOption {
      type = lib.types.number;
      default = 40;
      description = "Switch to light mode when ambient light rises above this many lux.";
    };

    interval = lib.mkOption {
      type = lib.types.number;
      default = 0.5;
      description = "Seconds between sensor readings.";
    };

    confirm = lib.mkOption {
      type = lib.types.ints.positive;
      default = 2;
      description = "Consecutive readings past a threshold required before switching.";
    };

    logFile = lib.mkOption {
      type = lib.types.str;
      default = "/tmp/autodark.log";
      description = "File that receives autodark's output when it isn't run from a terminal.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.darkBelow < cfg.lightAbove;
        message = "services.autodark.darkBelow must be lower than services.autodark.lightAbove.";
      }
      {
        assertion = cfg.interval > 0;
        message = "services.autodark.interval must be greater than 0.";
      }
    ];

    environment.systemPackages = [ cfg.package ];

    system.defaults.CustomUserPreferences."com.jackrhoa.autodark" = {
      DarkBelow = cfg.darkBelow;
      LightAbove = cfg.lightAbove;
      Interval = cfg.interval;
      Confirm = cfg.confirm;
      LogFile = cfg.logFile;
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      if /usr/bin/pgrep -qxu ${user} autodark; then
        echo "restarting autodark..." >&2
        /usr/bin/pkill -xu ${user} autodark
        for _ in $(/usr/bin/seq 50); do
          /usr/bin/pgrep -qxu ${user} autodark || break
          /bin/sleep 0.1
        done
        /bin/launchctl asuser "$(/usr/bin/id -u ${user})" /usr/bin/sudo -u ${user} /usr/bin/open ${lib.escapeShellArg appPath}
      fi
    '';
  };
}
