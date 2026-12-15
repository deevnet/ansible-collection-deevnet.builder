# -*- coding: utf-8 -*-
"""Filters for the time_sync role."""

import ipaddress

from ansible.errors import AnsibleFilterError


def vlan_gateway(ip, vlans):
    """The gateway of the deevnet_vlans segment whose subnet holds `ip`.

    Args:
        ip: An IPv4 address, such as a host's ansible_host.
        vlans: deevnet_vlans from the inventory: name -> {subnet, gateway, ...}.

    Returns:
        That segment's gateway address.

    Raises:
        AnsibleFilterError: when no segment holds the address, or more than one.
    """
    try:
        addr = ipaddress.ip_address(str(ip))
    except ValueError as e:
        raise AnsibleFilterError("vlan_gateway: %r is not an IP address: %s" % (ip, e))
    found = []
    for name, v in (vlans or {}).items():
        if not isinstance(v, dict) or not v.get('subnet') or not v.get('gateway'):
            continue
        if addr in ipaddress.ip_network(str(v['subnet']), strict=False):
            found.append((name, str(v['gateway'])))
    if len(found) != 1:
        raise AnsibleFilterError(
            "vlan_gateway: %s is in %s segment(s) of deevnet_vlans (%s); expected exactly one. "
            "Set time_sync_servers for this host instead."
            % (ip, len(found), ', '.join(n for n, _ in found) or 'none'))
    return found[0][1]


class FilterModule(object):
    def filters(self):
        return {'vlan_gateway': vlan_gateway}
