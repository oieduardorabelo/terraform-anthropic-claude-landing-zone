// TERRAMATE: GENERATED AUTOMATICALLY DO NOT EDIT

terraform {
  backend "s3" {
    bucket       = "acme-terraform-state"
    encrypt      = true
    key          = "claude-org/acme-org.tfstate"
    region       = "ap-southeast-2"
    use_lockfile = true
  }
}
