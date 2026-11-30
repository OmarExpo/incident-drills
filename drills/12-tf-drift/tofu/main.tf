# Drill 12: a stand-in for a cloud firewall rule (like an Azure NSG rule), managed with OpenTofu.
# It writes a local JSON file instead of calling a cloud API, so it runs anywhere for free.
# The workflow is identical to real cloud resources: plan, apply, detect drift.

terraform {
  required_version = ">= 1.6"
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "ssh_allowed_cidrs" {
  description = "Source ranges allowed to SSH to the prod VMs"
  type        = list(string)
}

resource "local_file" "nsg_ssh_rule" {
  filename = "${path.module}/out/nsg-prod-ssh-rule.json"
  content = jsonencode({
    name      = "ssh"
    priority  = 100
    access    = "Allow"
    port      = 22
    protocol  = "Tcp"
    sources   = var.ssh_allowed_cidrs
    managedBy = "opentofu: drills/12-tf-drift"
  })
}

output "rule_file" {
  value = local_file.nsg_ssh_rule.filename
}
