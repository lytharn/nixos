{ lib, ... }:
{
  _class = "clan.service";
  manifest.name = "slask/sudo-agent-auth";
  manifest.description = "sudo on the servers authenticated by the desktops' forwarded SSH agent";
  manifest.readme = ''
    `server` machines let wheel users pass sudo by proving, through a forwarded ssh-agent, that
    they hold one of their `users.users.<user>.openssh.authorizedKeys`; the password still works
    as a fallback. `client` machines forward their agent to the servers, both for
    `ssh <server>` and for `clan machines update`.

    The trade-off: while a session is open, root on the server can use the forwarded agent to
    reach whatever that key opens. So only the servers get it, never `Host *`.
  '';

  roles.server = {
    description = "Hosts whose sudo accepts a forwarded agent key";
    perInstance =
      { ... }:
      {
        nixosModule = {
          # Enables it for sudo, whose PAM service already asks for it, and keeps SSH_AUTH_SOCK
          # through sudo. Its default key file is root-owned, so it can't be edited to let in a
          # new key.
          security.pam.sshAgentAuth.enable = true;
          clan.core.networking.forwardAgent = true;
        };
      };
  };

  roles.client = {
    description = "Hosts that forward their agent to the servers";
    perInstance =
      { roles, ... }:
      {
        nixosModule = {
          programs.ssh.extraConfig = ''
            Host ${lib.concatMapStringsSep " " (m: "${m} ${m}.*") (lib.attrNames roles.server.machines)}
              ForwardAgent yes
          '';
        };
      };
  };
}
