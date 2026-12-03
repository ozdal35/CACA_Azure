# Terraform settings + the Render provider (https://registry.terraform.io/providers/render-oss/render)
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    render = {
      source  = "render-oss/render"
      version = "~> 1.9" # latest at time of writing: 1.9.1
    }
  }
}

provider "render" {
  api_key  = var.render_api_key  # sensitive, comes from terraform.tfvars (gitignored)
  owner_id = var.render_owner_id # workspace / owner ID (usr-... or tea-...)

  # Make `terraform apply` wait until the web service deploy has finished
  wait_for_deploy_completion = true
}
