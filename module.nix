{ config, lib, pkgs, ... }:

let
  cfg = config.services.autodark;
  program = lib.getExe cfg.package;
in
{
  options.services.autodark = {
    enable = lib.mkEnableOption "autodark, automatic dark mode driven by the ambient light sensor";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalMD "the `autodark` package from this flake";
      description = "The autodark package to run.";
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
      description = "File that receives the agent's stdout and stderr.";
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

    launchd.user.agents.autodark.serviceConfig = {
      ProgramArguments = [
        program
        "-d" (toString cfg.darkBelow)
        "-l" (toString cfg.lightAbove)
        "-i" (toString cfg.interval)
        "-c" (toString cfg.confirm)
      ];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      LimitLoadToSessionType = "Aqua";
      ProcessType = "Interactive";
      StandardOutPath = cfg.logFile;
      StandardErrorPath = cfg.logFile;
    };
  };
}
