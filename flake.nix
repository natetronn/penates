{
  # A development shell for building, testing and running Penates from this checkout on Nix or NixOS:
  #   nix develop                 # then cargo build --workspace, cargo test --workspace, ...
  #   nix develop -c cargo test --workspace
  # Rust itself comes from rustup, which follows rust-toolchain.toml. Node and Python (the website and
  # the scripts) are not included: use your own.
  description = "Penates development shell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { nixpkgs, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAll (pkgs: {
        default = pkgs.mkShell {
          nativeBuildInputs = with pkgs; [
            rustup pkg-config
            # scripts/smoke-linux.sh: xvfb-run -a dbus-run-session -- ./scripts/smoke-linux.sh
            xvfb-run dbus desktop-file-utils imagemagick
          ];
          buildInputs = with pkgs; [
            gtk3 webkitgtk_4_1 libsoup_3 openssl glib librsvg
            # Loaded at run time: the tray icon (dlopen), HTTPS in the web view, and audio and video.
            libayatana-appindicator glib-networking
            gst_all_1.gst-plugins-base gst_all_1.gst-plugins-good gst_all_1.gst-plugins-bad
          ];
          # What wrapGAppsHook would give an installed build: TLS for the web view, GTK's settings
          # schemas (the file chooser), media plugins and the tray library.
          shellHook = ''
            export GIO_EXTRA_MODULES=${pkgs.glib-networking}/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}
            export XDG_DATA_DIRS=${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}:${pkgs.gtk3}/share/gsettings-schemas/${pkgs.gtk3.name}''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}
            export GST_PLUGIN_SYSTEM_PATH_1_0=${pkgs.lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" (with pkgs.gst_all_1; [ gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad ])}
            export LD_LIBRARY_PATH=${pkgs.lib.makeLibraryPath [ pkgs.libayatana-appindicator ]}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
          '';
        };
      });
    };
}
