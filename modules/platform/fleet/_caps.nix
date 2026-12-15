# TODO: move each entry into the file of the feature that provides it, then delete this
{
  fleet.caps = {
    monitoring.description = "the site's prometheus and grafana server";
    auth-server.description = "the site's authentik server";
    auth-ldap.description = "the site's authentik ldap outpost";
    storage.description = "the site's nfs store";
    radio.description = "the site's liquidsoap radio stream";
    pbx.description = "the site's phone system";
    edge.description = "a caddy ingress host, one of a keepalived pair or alone";
    dns.description = "a bind resolver, one of a keepalived pair or alone";
  };
}
