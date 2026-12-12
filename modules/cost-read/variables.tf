variable "sid" {
  description = "Statement id in the policy."
  type        = string
  default     = "ReadCosts"

  validation {
    condition     = can(regex("^[A-Za-z0-9]{1,64}$", var.sid))
    error_message = "A statement id is 1 to 64 letters and digits."
  }
}

variable "forecast" {
  description = "Also allow `ce:GetCostForecast`, the month's forecast spend."
  type        = bool
  default     = false
}

variable "dimension_values" {
  description = "Also allow `ce:GetDimensionValues`, to list the services, accounts or tags costs can be grouped by."
  type        = bool
  default     = false
}
