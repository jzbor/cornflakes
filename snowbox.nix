# snowbox
#
# The goal of snowbox is to allow to easily sandbox applications in a Nix(OS) environment.
# It is not intended to provide full isolation from the host system, but rather to restrict
# what data the application has access to.

pkgs:

rec {
  snowboxBasePackages = with pkgs; [
    util-linux
    bash
    coreutils
    curl
    file
    findutils
    gnugrep
    gnused
  ];

  snowboxExtendedPackages = with pkgs; [
    binutils
    diffutils
    fd
    gawk
    git
    gnutar
    gzip
    jq
    less
    procps
    ripgrep
    rsync
    tree
    unzip
    which
    xz
  ];

  snowboxDefaults = {
    # Enable bindings for x11, wayland, pipewire, etc.
    # This punches a pretty big hole in the sandbox.
    # also note that x11 in itself already makes security aspects
    # of sandboxing pretty much ineffective.
    # The only reason to have this option is to limit the user files
    # a program has access to at runtime without considering any exploits.
    gui = false;

    # Include base packages useful for debugging and most applications
    # that rely on a UNIX-y environment.
    enableBasePackages = true;

    # Include additional packages considered standard for a full UNIX-y environment
    enableExtendedPackages = true;

    # Extra Nix packages to add to the environment
    extraPackages = [];

    # Extra paths to bind in the sandbox (read-only)
    # The paths will be created on the host if they do not exist yet
    extraRoPaths = [];

    # Extra paths to bind in the sandbox (read/write)
    # The paths will be created on the host if they do not exist yet
    extraPaths = [];

    # Extra environment variables to set inside the sandbox
    extraEnv = {};

    # Extra arguments for bwrap(1)
    extraBwrapArgs = [];

    # Share current system path, nix profiles and full system /etc
    shareSystem = false;

    # Share current environment (avoid clearenv(3))
    shareEnv = false;

    # Share current working directory (will also be used as new cwd
    shareCwd = false;

    # Share network access (no isolation will be applied for the network in this case)
    network = true;

    # Allow access to the Nix daemon inside the VM, a Nix package may have to be added separately (see extraPackages)
    nix = false;

    # Call setsid(2) on the sandboxed process (increases security, may impact usability of TUI programs)
    setsid = true;
  };

  snowboxScript = args: pkgs.writeShellApplication (with pkgs.lib; let
    packages = (if args.enableBasePackages then snowboxBasePackages else [])
      ++ (if args.enableExtendedPackages then snowboxExtendedPackages else [])
      ++ args.extraPackages or [];
    networkOpts = strings.join " " [
      "--share-net"
      "--ro-bind-try /etc/resolv.conf /etc/resolv.conf"
      "--ro-bind-try /etc/static/resolv.conf /etc/static/resolv.conf"
      "--ro-bind-try /run/systemd/resolve /run/systemd/resolve"
    ];
    systemOpts = strings.join " " [
      "--setenv PATH \"${makeBinPath packages}:$PATH\""
      "--ro-bind-try /run/current-system/ /run/current-system/"
      "--ro-bind-try /nix/var/nix/profiles/ /nix/var/nix/profiles"
      "--ro-bind-try \"$HOME/.nix-profile\" \"$HOME/.nix-profile\""
      "--ro-bind /etc /etc"
    ];
    etcOpts = strings.join " " (map (p: "--ro-bind-try \"${p}\" \"${p}\"") [
      "/etc/ssl" "/etc/static/ssl" "/etc/ca-certificates"
      "/etc/lsb-release" "/etc/os-release" "/etc/static/lsb-release" "/etc/static/os-release"
      "/etc/locale.conf" "/etc/static/locale.conf" "/etc/localtime" "/etc/static/localtime"
      "/etc/inputrc" "/etc/static/inputrc"
      "/etc/hosts" "/etc/static/hosts"
      "/etc/passwd" "/etc/static/passwd" "/etc/group" "/etc/static/group"
    ]);
    xdgOpts = strings.join " " [
      "--setenv XDG_CACHE_HOME \"$XDG_CACHE_HOME\""
      "--setenv XDG_CONFIG_HOME \"$XDG_CONFIG_HOME\""
      "--setenv XDG_DATA_HOME \"$XDG_DATA_HOME\""
      "--setenv XDG_STATE_HOME \"$XDG_STATE_HOME\""
      "--dir \"$XDG_CACHE_HOME\""
      "--dir \"$XDG_CONFIG_HOME\""
      "--dir \"$XDG_DATA_HOME\""
      "--dir \"$XDG_STATE_HOME\""
    ];
    nixOpts = strings.join " " [
      "--ro-bind-try /nix /nix"
      "--ro-bind-try /etc/nix /etc/nix"
      "--ro-bind-try /etc/static/nix /etc/static/nix"
      "--ro-bind-try /etc/nixpkgs /etc/nixpkgs"
      "--ro-bind-try /etc/static/nixpkgs /etc/static/nixpkgs"
      "$(carry_env NIX_PATH)"
    ];
    guiOpts = pkgs.lib.strings.join " " [
      "--bind \"$XDG_RUNTIME_DIR\" \"$XDG_RUNTIME_DIR\""
      "--setenv XDG_RUNTIME_DIR \"$XDG_RUNTIME_DIR\""
      "--ro-bind /etc/fonts /etc/fonts"
      "--ro-bind /etc/static/fonts /etc/static/fonts"
      "$(carry_env GTK_PATH)"
      # x11
      "--bind-try /tmp/.X11-unix/X0 /tmp/.X11-unix/X0"
      "$(carry_env DISPLAY)"
      "--ro-bind-try \"$XAUTHORITY\" \"$XAUTHORITY\""
      "$(carry_env XAUTHORITY)"
      "$(carry_env XCURSOR_THEME)"
      "$(carry_env XCURSOR_PATH)"
      # wayland, pipewire/pulse/alsa and more
      "--ro-bind-try /etc/alsa /etc/alsa"
      "--ro-bind-try /etc/static/alsa /etc/static/alsa"
      "--ro-bind-try /etc/pipewire /etc/pipewire"
      "--ro-bind-try /etc/static/pipewire /etc/static/pipewire"
      # dbus
      "--ro-bind-try /run/dbus /run/dbus"
      "--ro-bind-try /etc/dbus-1 /etc/dbus-1"
      "--ro-bind-try /etc/static/dbus-1 /etc/static/dbus-1"
      "$(carry_env DBUS_SESSION_BUS_ADDRESS)"
      # opengl
      "--ro-bind-try /run/opengl-driver /run/opengl-driver"
      # cups
      "$(carry_env CUPS_DATADIR)"
      # devices
      "--dev-bind-try /dev/dri /dev/dri"
      "--dev-bind-try /dev/input /dev/input"
      "--dev-bind-try /dev/ntsync /dev/ntsync"
      "--dev-bind-try /dev/hugepages /dev/hugepages"
      "--dev-bind-try /dev/snd /dev/snd"
      "--dev-bind-try /dev/fuse /dev/fuse"
      "--dev-bind-try /sys/block /sys/block"
      "--dev-bind-try /sys/bus /sys/bus"
      "--dev-bind-try /sys/dev /sys/dev"
      "--dev-bind-try /sys/devices /sys/devices"
      "--dev-bind-try /sys/module /sys/module"
    ];
    emitEnv = env: strings.join " " (mapAttrsToList (n: v: "--setenv \"${n}\" \"${v}\"") env);
    emitPath = packages: "--setenv PATH \"${makeBinPath packages}\"";
    emitBinds = mut: paths: strings.join " " (map (p: "--${if mut then "" else "ro-"}bind \"${p}\" \"${p}\"") paths);
    createPaths = paths: strings.join " && " (map (p: "(if ! [ -e \"${p}\" ]; then mkdir -pv \"${p}\"; fi)") paths);
  in {
    name = "snowbox";
    excludeShellChecks = [ "SC2046" ];  # resplitting is used as a feature here
    text = ''
      XDG_CACHE_HOME="''${XDG_CACHE_HOME:-$HOME/.cache}"
      XDG_CONFIG_HOME="''${XDG_CONFIG_HOME:-$HOME/.config}"
      XDG_DATA_HOME="''${XDG_DATA_HOME:-$HOME/.local/share}"
      XDG_STATE_HOME="''${XDG_STATE_HOME:-$HOME/.local/state}"

      ${createPaths (args.extraRoPaths ++ args.extraPaths)}

      emit_locales () {
        for e in $(env | grep '^LC_' | sed 's/=.*//'); do
          printf -- '--setenv %s %s ' "$e" "$(eval "echo \"\$$e\"")"
        done
      }

      carry_env () {
        if [ -n "$(eval "echo \"\$$1\"")" ]; then
          printf -- '--setenv %s %s ' "$1" "$(eval "echo \"\$$1\"")"
        fi
      }

      ${pkgs.bubblewrap}/bin/bwrap \
        --unshare-all \
        --die-with-parent \
        ${if args.setsid then "--new-session" else ""} \
        ${if args.shareEnv then "" else "--clearenv"} \
        --hostname "$(< /etc/hostname)-snowbox" \
        --setenv HOME "$HOME" $(carry_env TERM) $(carry_env LANG) $(carry_env EDITOR) \
        --dev /dev --proc /proc --tmpfs /tmp \
        --ro-bind /bin/sh /bin/sh --ro-bind /usr/bin/env /usr/bin/env \
        --ro-bind /nix/store /nix/store \
        $(emit_locales) \
        ${etcOpts} \
        ${if args.network then networkOpts else ""} \
        ${if args.shareCwd then "--bind \"$(pwd)\" \"$(pwd)\" --chdir \"$(pwd)\"" else ""} \
        ${if args.gui then guiOpts else ""} \
        ${if args.shareSystem then systemOpts else emitPath packages} \
        ${emitEnv args.extraEnv} \
        ${xdgOpts} \
        ${if args.nix then nixOpts else ""} \
        ${emitBinds false args.extraRoPaths} \
        ${emitBinds true args.extraPaths} \
        --dir "$HOME" \
        ${strings.join " " args.extraBwrapArgs} \
        "$@"
      '';
    }
  );

  snowboxWrapBin = package: args: pkgs.stdenvNoCC.mkDerivation {
    pname = "snowbox-bin-${package.pname}";
    version = package.version;

    dontUnpack = true;
    dontInstall = true;
    buildPhase = ''
      # adjust binary paths
      for bin_name in $(find ${package}/bin -executable -mindepth 1 -maxdepth 1 -printf '%f\n'); do
        mkdir -p $out/bin
        echo "#!${pkgs.bash}/bin/bash" > "$out/bin/$bin_name"
        echo "${snowboxScript (snowboxDefaults // args)}/bin/snowbox \"${package}/bin/$bin_name\" \"\$@\"" >> "$out/bin/$bin_name"
        chmod +x "$out/bin/$bin_name"
      done

      echo "#!${pkgs.bash}/bin/bash" > "$out/bin/snowbox-enter-${package.pname}"
      echo "${snowboxScript (snowboxDefaults // args)}/bin/snowbox ${pkgs.bash}/bin/bash \"\$@\"" >> "$out/bin/snowbox-enter-${package.pname}"
      chmod +x "$out/bin/snowbox-enter-${package.pname}"

      # adjust desktop files
      for desktop_name in $(find ${package}/share/applications -name '*.desktop' -maxdepth 1 -printf '%f\n'); do
        mkdir -p $out/share/applications
        substitute "${package}/share/applications/$desktop_name" "$out/share/applications/$desktop_name" --replace ${package} "$out"
      done
    '';
  };

  snowboxWrap = package: args: pkgs.symlinkJoin ({
    pname = args.pname or "snowbox-${package.pname}";
    version = package.version;
    paths = [ (snowboxWrapBin package args) package ];
  } // (if package ? meta then { inherit (package) meta; } else {}));
}
