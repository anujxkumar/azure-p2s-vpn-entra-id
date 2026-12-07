# Adds P2S (Entra ID, OpenVPN) to a VPN gateway defined in Terraform.
# If the gateway lives in azure-s2s-vpn-gateway, merge this block into that resource instead.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

variable "subscription_id" {
  type = string
}
variable "tenant_id" {
  type = string
}
variable "resource_group" {
  type    = string
  default = "rg-hub-network"
}
variable "location" {
  type    = string
  default = "eastus"
}
variable "gateway_subnet_id" {
  type = string
}
variable "public_ip_id" {
  type = string
}
variable "client_pool" {
  type    = string
  default = "172.16.201.0/24"
}
variable "audience" {
  type    = string
  default = "c632b3df-fb67-4d84-bdcf-b95ad541b5c8" # Microsoft-registered Azure VPN Client
}

resource "azurerm_virtual_network_gateway" "vpngw" {
  name                = "vpngw-hub"
  location            = var.location
  resource_group_name = var.resource_group
  type                = "Vpn"
  vpn_type            = "RouteBased"
  sku                 = "VpnGw1AZ"
  generation          = "Generation1"

  ip_configuration {
    name                          = "gwipconfig1"
    public_ip_address_id          = var.public_ip_id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = var.gateway_subnet_id
  }

  vpn_client_configuration {
    address_space        = [var.client_pool]
    vpn_client_protocols = ["OpenVPN"]
    vpn_auth_types       = ["AAD"]
    aad_tenant           = format("https://login.microsoftonline.com/%s", var.tenant_id)
    aad_issuer           = format("https://sts.windows.net/%s/", var.tenant_id)
    aad_audience         = var.audience
  }
}
