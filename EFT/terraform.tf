terraform {
  required_version = ">= 1.10"

  # Configuracion parcial del backend remoto S3 (los parametros de cuenta se cargan con -backend-config="backend.hcl")
  backend "s3" {}

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }
}
