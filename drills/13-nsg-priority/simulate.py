#!/usr/bin/env python3
"""Show how Azure would evaluate inbound traffic against the NSG rules in Git (no Azure needed).
Usage: python3 drills/13-nsg-priority/simulate.py <port> <source-ip>
       python3 drills/13-nsg-priority/simulate.py 8883 203.0.113.50"""
import ipaddress
import json
import os
import sys

port, source = int(sys.argv[1]), ipaddress.ip_address(sys.argv[2])
here = os.path.dirname(os.path.abspath(__file__))
rules = json.load(open(os.path.join(here, "tofu", "nsg-rules.auto.tfvars.json")))["nsg_rules"]
# Azure adds these default rules to every NSG; they can't be deleted, only overridden by lower numbers.
rules += [
    {"name": "AllowVnetInBound (default)", "priority": 65000, "access": "Allow", "port": "*", "source": "VirtualNetwork"},
    {"name": "AllowAzureLoadBalancerInBound (default)", "priority": 65001, "access": "Allow", "port": "*", "source": "AzureLoadBalancer"},
    {"name": "DenyAllInBound (default)", "priority": 65500, "access": "Deny", "port": "*", "source": "*"},
]


def port_matches(rule_port):
    if rule_port == "*":
        return True
    if "-" in rule_port:
        lo, hi = map(int, rule_port.split("-"))
        return lo <= port <= hi
    return int(rule_port) == port


def source_matches(rule_source):
    if rule_source in ("*", "Internet", "Any"):
        return True
    if rule_source == "VirtualNetwork":
        return source.is_private   # simplification: treat private addresses as "inside the VNet"
    if rule_source == "AzureLoadBalancer":
        return False
    return source in ipaddress.ip_network(rule_source, strict=False)


print(f"Inbound TCP {source} -> port {port}. Rules in the order Azure checks them:\n")
for r in sorted(rules, key=lambda r: r["priority"]):
    hit = port_matches(r["port"]) and source_matches(r["source"])
    print(f"  {r['priority']:>5}  {r['access']:<5}  port {r['port']:<5} from {r['source']:<18} {r['name']}"
          + ("   <-- FIRST MATCH" if hit else ""))
    if hit:
        print(f"\nResult: {r['access'].upper()} by '{r['name']}' (priority {r['priority']}). Rules below it are never checked.")
        break
