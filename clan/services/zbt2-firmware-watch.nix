{ ... }:
{
  _class = "clan.service";
  manifest.name = "slask/zbt2-firmware-watch";
  manifest.description = "Daily check for a new stable ZBT-2 firmware release, alerting via ntfy";
  manifest.readme = ''
    The ZBT-2 on serx runs a beta OpenThread RCP firmware from Nabu Casa's
    silabs-firmware-builder, for the watchdog that resets the adapter when its firmware hangs.
    Once a stable release carries it, the dongle should move back to stable.

    Daily, this asks GitHub for the repo's latest non-prerelease release and, if its tag differs
    from `settings.knownRelease`, pushes one alert per tag (naming the ZBT-2 OpenThread RCP
    image) to the `alerts` topic on serx's ntfy, with the shared `ntfy-alerts` token
    (clan/ntfy-alerts.nix). A failed check shows as a failed unit, not as an alert.

    After an alert: download the image to serx, flash it with
    `universal-silabs-flasher --device /dev/ttyACM0 flash --profile zbt2 --firmware <gbl>`
    (from `nixpkgs#python3Packages.universal-silabs-flasher`) with otbr-agent stopped, then set
    `knownRelease` to the new tag, or drop the instance once the dongle is on stable.
  '';

  roles.default = {
    description = "Machine that watches for ZBT-2 firmware releases";
    interface =
      { lib, ... }:
      {
        options.knownRelease = lib.mkOption {
          type = lib.types.str;
          description = "Tag of the newest stable release already acted on.";
        };
      };
    perInstance =
      { settings, ... }:
      {
        nixosModule =
          {
            config,
            lib,
            pkgs,
            ...
          }:
          {
            imports = [ ../ntfy-alerts.nix ];

            systemd.services.zbt2-firmware-watch = {
              description = "Check for a new stable ZBT-2 firmware release";
              wants = [ "network-online.target" ];
              after = [ "network-online.target" ];
              path = [
                pkgs.curl
                pkgs.jq
              ];
              serviceConfig = {
                Type = "oneshot";
                DynamicUser = true;
                StateDirectory = "zbt2-firmware-watch";
                LoadCredential = "token:${config.clan.core.vars.generators.ntfy-alerts.files.token.path}";
              };
              # The token goes in via a header file, keeping it out of curl's argv.
              script = ''
                release=$(curl -fsS --retry 5 --retry-all-errors \
                  https://api.github.com/repos/NabuCasa/silabs-firmware-builder/releases/latest)
                tag=$(jq -er .tag_name <<<"$release")
                seen="$STATE_DIRECTORY/alerted"
                if [ "$tag" = ${lib.escapeShellArg settings.knownRelease} ] \
                  || [ "$(cat "$seen" 2>/dev/null)" = "$tag" ]; then
                  exit 0
                fi
                image=$(jq -r '[.assets[].name | select(startswith("zbt2_openthread_rcp"))][0] // "none"' <<<"$release")
                printf '%s\nZBT-2 OpenThread RCP: %s\n' "$(jq -r .html_url <<<"$release")" "$image" \
                  | curl -fsS --retry 10 --retry-delay 30 --retry-all-errors \
                      -H @<(printf 'Authorization: Bearer %s\n' "$(cat "$CREDENTIALS_DIRECTORY/token")") \
                      -H "Title: ZBT-2: stable firmware $tag released" \
                      -H "Tags: package" \
                      --data-binary @- \
                      https://ntfy.gate-catla.ts.net/alerts
                printf '%s' "$tag" > "$seen"
              '';
            };
            systemd.timers.zbt2-firmware-watch = {
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnCalendar = "daily";
                RandomizedDelaySec = "1h";
                Persistent = true;
              };
            };
          };
      };
  };
}
