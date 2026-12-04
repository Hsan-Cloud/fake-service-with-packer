variable "owner" {
  type        = string
  description = "Owner tag to which the artifacts belong"
  default     = "hsan"
}

variable "aws_region" {
  type        = string
  description = "AWS Region for image"
  default     = "ap-northeast-1"
}

variable "aws_instance_type" {
  type        = string
  description = "Instance Type for Image"
  default     = "t3.small"
}
