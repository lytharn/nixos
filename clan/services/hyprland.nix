{ ... }:
{
  _class = "clan.service";
  manifest.name = "slask/hyprland";
  manifest.description = "System-level Hyprland desktop (Ly, portals, keyring, session) on member machines";
  manifest.readme = ''
    System-level pieces of the Hyprland desktop: Ly display manager (matrix
    animation), UWSM session, xdg portals, gnome-keyring, udisks2 and supporting
    packages. lytharn's compositor config lives in the Home-Manager hyprland module.
    Applied to desktop machines.
  '';

  roles.default = {
    description = "Desktop machines running the Hyprland session";
    perInstance =
      { ... }:
      {
        nixosModule =
          {
            config,
            lib,
            pkgs,
            ...
          }:
          let
            # Half-width katakana (U+FF65..U+FF9F) — 8-pixel-wide so it fits the
            # Linux console cell, and matches the glyphs used in the Matrix movie.
            katakanaSet = pkgs.writeText "halfwidth-katakana.set" (
              lib.concatMapStringsSep "\n" (i: "U+${lib.toHexString i}") (lib.range 65381 65439)
            );

            # nixpkgs' unifont ships no BDF (only pcf/otf and the .hex source), so
            # build one with unifont's own hex2bdf.
            unifontBdf = pkgs.runCommand "unifont.bdf" { } ''
              ${pkgs.unifont.bin}/bin/hex2bdf \
                ${pkgs.unifont.doc}/share/unifont/unifont.hex > $out
            '';

            matrixConsoleFont = pkgs.runCommand "matrix-console.psf" { } ''
              ${pkgs.bdf2psf}/bin/bdf2psf --fb \
                ${unifontBdf} \
                ${pkgs.bdf2psf}/share/bdf2psf/standard.equivalents \
                ${pkgs.bdf2psf}/share/bdf2psf/fontsets/Lat15.256+${katakanaSet}+${pkgs.bdf2psf}/share/bdf2psf/useful.set \
                512 \
                $out
            '';
          in
          {
            services.displayManager.ly = {
              enable = true;
              settings = {
                clock = "%F %T";
                animation = "matrix";
                cmatrix_min_codepoint = "0xFF65";
                cmatrix_max_codepoint = "0xFF9F";
                # Format 0xSSRRGGBB. SS - styling bits, 0x01 bold, 0x02 underline etc.
                bg = "0x00000000";
                fg = "0x00800080";
                border_fg = "0x00000080";
                cmatrix_fg = "0x000000FF";
                cmatrix_head_col = "0x01FFFFFF";
              };
            };

            # Load the half-width katakana font onto Ly's TTY so the matrix
            # animation has glyphs to draw. Set per-TTY here rather than via
            # console.font because we only care about tty1, where Ly runs.
            systemd.services.display-manager.serviceConfig.ExecStartPre = [
              "${pkgs.kbd}/bin/setfont -C /dev/tty1 ${matrixConsoleFont}"
            ];

            # The system half of Hyprland (session entry, polkit, portals) that HM can't provide.
            programs.hyprland.enable = true;
            # Manage the session with UWSM (Universal Wayland Session Manager).
            # Installs the systemd user units. The uwsm-managed Hyprland session entry
            # registers Hyprland as a UWSM compositor.
            programs.hyprland.withUWSM = true;
            # Offer ly only the uwsm-managed entry: plain Hyprland misses the systemd user
            # environment (SSH_AUTH_SOCK from gcr-ssh-agent, which serx-built deploys forward),
            # and a login that lands on it (ly remembers the last choice) goes unnoticed.
            # uwsm still finds hyprland.desktop through the system profile.
            services.displayManager.sessionPackages = lib.mkForce [
              (pkgs.symlinkJoin {
                name = "hyprland-uwsm-session";
                paths = [ config.programs.hyprland.package ];
                postBuild = ''rm "$out/share/wayland-sessions/hyprland.desktop"'';
                passthru.providedSessions = [ "hyprland-uwsm" ];
              })
            ];

            # PAM must be configured to enable swaylock to perform authentication.
            security.pam.services.swaylock = { };

            # System daemon backing the udiskie auto-mounter enabled in the home module.
            services.udisks2.enable = true;

            # Secret service (login keyring) for apps that store credentials there.
            # Unlocked automatically on login via PAM.
            services.gnome.gnome-keyring.enable = true;
            security.pam.services.ly.enableGnomeKeyring = true;
            # Keep keyring password in sync when changing the login password via `passwd`.
            security.pam.services.passwd.enableGnomeKeyring = true;

            services.dbus.enable = true;
            xdg.portal = {
              enable = true;
              wlr.enable = true;
              # gtk portal needed to make gtk apps happy
              extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
            };

            environment.systemPackages = with pkgs; [
              adwaita-icon-theme # Missing icons in GTK applications without a theme
              hyprpaper
              wayshot
              wl-clipboard
              xdg-utils # For opening default programs when clicking links (a full DE would supply this)
            ];
          };
      };
  };
}
