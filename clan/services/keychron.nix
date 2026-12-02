{ ... }:
{
  _class = "clan.service";
  manifest.name = "slask/keychron";
  manifest.description = "Lets the logged-in user reach Keychron keyboards from the web Launcher";
  manifest.readme = ''
    Grants the seat's user access to Keychron (USB vendor 3434) hidraw devices, so the
    WebHID-based launcher.keychron.com can configure and update them from Chromium.
  '';

  roles.default = {
    description = "Desktop machines a Keychron keyboard gets plugged into";
    perInstance =
      { ... }:
      {
        nixosModule =
          { pkgs, ... }:
          {
            # uaccess only works in a rules file sorted before systemd's 73-seat-late.rules,
            # which services.udev.extraRules (99-local.rules) isn't.
            services.udev.packages = [
              (pkgs.writeTextFile {
                name = "keychron-udev-rules";
                destination = "/etc/udev/rules.d/70-keychron.rules";
                text = ''
                  KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3434", TAG+="uaccess"
                '';
              })
            ];
          };
      };
  };
}
