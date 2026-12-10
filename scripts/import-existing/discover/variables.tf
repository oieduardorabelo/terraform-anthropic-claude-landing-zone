variable "organization_id" {
  description = "UUID of the organization to read. Shown by `ant auth status` and in Claude Console settings. The provider stops if the profile belongs to another org."
  type        = string
}

variable "profile" {
  description = "Name of the `ant` profile signed in with the org:admin scope."
  type        = string
  default     = "admin"
}
