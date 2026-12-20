{
  # Penates on Nix and NixOS.
  #   nix run github:natetronn/penates           # the manager, built from source
  #   nix profile add github:natetronn/penates   # or add packages.<system>.default to a NixOS config
  # A development shell for building, testing and running Penates from this checkout:
  #   nix develop                 # then cargo build --workspace, cargo test --workspace, ...
  #   nix develop -c cargo test --workspace
  # In the shell, Rust comes from rustup, which follows rust-toolchain.toml. Node and Python (the website
  # and the scripts) are not included: use your own.
  description = "Penates: turn websites into desktop apps";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAll (pkgs: rec {
        default = penates;
        penates = pkgs.rustPlatform.buildRustPackage {
          pname = "penates";
          version = (pkgs.lib.importTOML ./Cargo.toml).workspace.package.version;
          src = self;
          cargoLock.lockFile = ./Cargo.lock;
          cargoBuildFlags = [ "--workspace" ];
          # The manager's page is embedded in the program, as in a release.
          buildFeatures = [ "penates-desktop/custom-protocol" ];
          # The version Penates shows: "<version>+<commit>" ("+dirty" for an uncommitted checkout), so a
          # build from a branch is never mistaken for a release (see crates/penates-core/build.rs).
          PENATES_BUILD_REV = self.shortRev or "dirty";
          # CI runs the tests, on Linux, Windows and macOS; some need Node or a display.
          doCheck = false;

          nativeBuildInputs = with pkgs; [ pkg-config wrapGAppsHook3 autoPatchelfHook ];
          buildInputs = with pkgs; [
            gtk3 webkitgtk_4_1 libsoup_3 openssl glib librsvg glib-networking
            gst_all_1.gst-plugins-base gst_all_1.gst-plugins-good gst_all_1.gst-plugins-bad
          ];
          # The tray icon library is loaded with dlopen, so the linker can't see it: autoPatchelf adds it.
          runtimeDependencies = [ pkgs.libayatana-appindicator ];

          postInstall = ''
            install -Dm644 packaging/penates.desktop $out/share/applications/penates.desktop
            for s in 32 64 128; do
              install -Dm644 src-tauri/icons/''${s}x''${s}.png $out/share/icons/hicolor/''${s}x''${s}/apps/penates.png
            done
            install -Dm644 src-tauri/icons/128x128@2x.png $out/share/icons/hicolor/256x256/apps/penates.png
            install -Dm644 src-tauri/icons/icon.png       $out/share/icons/hicolor/512x512/apps/penates.png
            install -Dm644 src-tauri/icons/icon.svg       $out/share/icons/hicolor/scalable/apps/penates.svg
            install -Dm644 -t $out/share/licenses/penates LICENSE THIRD-PARTY-LICENSES.txt
          '';
          # App launchers name the program that runs them. A /nix/store path would break with every
          # update, so both programs are told to write the bare name, found on PATH. xdg-open hands
          # links to the browser and other programs.
          preFixup = ''
            gappsWrapperArgs+=(
              --set PENATES_DESKTOP penates-desktop
              --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.xdg-utils ]}
            )
          '';

          meta = {
            description = "Turn websites into desktop apps with their own window, icon and login";
            homepage = "https://getpenates.com";
            license = pkgs.lib.licenses.mit;
            mainProgram = "penates-desktop";
            platforms = systems;
          };
        };
      });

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
