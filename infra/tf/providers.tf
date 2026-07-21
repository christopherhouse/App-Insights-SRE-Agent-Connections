# providers.tf
#
# Provider + backend wiring for the Terraform take on the App Insights → SRE Agent
# connectors. Mirrors infra/bicep but uses:
#   - azapi   for Microsoft.App/agents/connectors (preview RP, not modelled by azurerm)
#   - azurerm for the Reader / Monitoring Reader role assignments
#
# State lives in a remote azurerm backend, authenticated with your `az login` identity
# (Azure AD — no storage account keys). The backend is declared with PARTIAL config
# (empty block below) so no environment-specific values are committed here — supply the
# concrete storage account / container / key at init time:
#
#   cp backend.hcl.example backend.hcl   # then fill in your values (backend.hcl is gitignored)
#   terraform init -backend-config=backend.hcl
#
# The signed-in principal needs the "Storage Blob Data Contributor" role on the state
# storage account, and the container must already exist.

terraform {
  required_version = ">= 1.5"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }

  backend "azurerm" {}
}

provider "azurerm" {
  features {}

  # Subscription that owns the SRE Agent. Role assignments target App Insights by
  # full resource ID, so they may land in other subscriptions this identity can reach.
  subscription_id = var.subscription_id
}

provider "azapi" {
  subscription_id = var.subscription_id
}
