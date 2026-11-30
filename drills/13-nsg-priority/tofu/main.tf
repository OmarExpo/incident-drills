# Drill 13: an Azure Network Security Group whose rules come from nsg-rules.auto.tfvars.json.
# CI only needs 'tofu validate' (no Azure account). Applying is optional and needs an Azure subscription.

terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# azurerm 4.x reads the subscription from ARM_SUBSCRIPTION_ID (or 'az account show' after 'az login').
provider "azurerm" {
  features {}
}

variable "location" {
  type    = string
  default = "northeurope"
}

variable "nsg_rules" {
  description = "Inbound rules. Azure checks them in priority order, LOWEST number first, and stops at the first match."
  type = list(object({
    name     = string
    priority = number
    access   = string
    protocol = string
    port     = string
    source   = string
  }))
}

resource "azurerm_resource_group" "iot" {
  name     = "rg-drill13-iot"
  location = var.location
}

resource "azurerm_network_security_group" "mqtt" {
  name                = "nsg-mqtt"
  location            = azurerm_resource_group.iot.location
  resource_group_name = azurerm_resource_group.iot.name

  dynamic "security_rule" {
    for_each = var.nsg_rules
    content {
      name                       = security_rule.value.name
      priority                   = security_rule.value.priority
      direction                  = "Inbound"
      access                     = security_rule.value.access
      protocol                   = security_rule.value.protocol
      source_port_range          = "*"
      destination_port_range     = security_rule.value.port
      source_address_prefix      = security_rule.value.source
      destination_address_prefix = "*"
    }
  }
}
