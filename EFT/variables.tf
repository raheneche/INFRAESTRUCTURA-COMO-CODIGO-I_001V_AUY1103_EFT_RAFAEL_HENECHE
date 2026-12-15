variable "aws_region" {
  type        = string
  description = "Región de AWS donde se desplegará la infraestructura"
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]+$", trimspace(var.aws_region)))
    error_message = "La región AWS debe tener un formato válido (ej. us-east-1, us-west-2)."
  }
}

variable "environment" {
  type        = string
  description = "Ambiente de despliegue de la plataforma (dev, qa o prod)"

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "El parámetro environment debe ser exactamente 'dev', 'qa' o 'prod'."
  }
}

variable "empresa" {
  type        = string
  description = "Nombre corto de la empresa utilizado para construir el prefijo corporativo de recursos"
  default     = "Duoc"

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9 -]{1,18}$", trimspace(var.empresa)))
    error_message = "El nombre de empresa debe tener entre 2 y 19 caracteres alfanuméricos, espacios o guiones, sin símbolos especiales."
  }
}

variable "proyecto" {
  type        = string
  description = "Nombre corto del proyecto utilizado para construir el prefijo y las etiquetas"
  default     = "Eval3"

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9 -]{1,18}$", trimspace(var.proyecto)))
    error_message = "El nombre de proyecto debe tener entre 2 y 19 caracteres alfanuméricos, espacios o guiones, sin símbolos especiales."
  }
}

variable "integrantes" {
  type        = list(string)
  description = "Lista con los nombres de los integrantes responsables del proyecto"
  default     = ["isidro benitez rondon", "rafael heneche"]

  validation {
    condition     = length(var.integrantes) >= 1
    error_message = "Debe especificar al menos un integrante en la lista var.integrantes."
  }
}

variable "vpc_cidr" {
  type        = string
  description = "Bloque CIDR IPv4 principal asignado a la VPC (ej. 10.10.0.0/16)"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && can(cidrnetmask(var.vpc_cidr)) && tonumber(split("/", var.vpc_cidr)[1]) <= 20
    error_message = "El valor de vpc_cidr debe ser una notación CIDR IPv4 válida con máscara igual o mayor a /20 (ej. 10.10.0.0/16)."
  }
}

variable "cantidad_zonas" {
  type        = number
  description = "Cantidad de zonas de disponibilidad (AZ) para distribuir las subredes (2 o 3)"

  validation {
    condition     = var.cantidad_zonas >= 2 && var.cantidad_zonas <= 3 && floor(var.cantidad_zonas) == var.cantidad_zonas
    error_message = "La cantidad_zonas debe ser un número entero entre 2 y 3 (mínimo 2 requerido por Application Load Balancer)."
  }
}

variable "crear_subred_datos" {
  type        = bool
  description = "Controla la creación condicional de subredes dedicadas para la capa de base de datos"
  default     = true
}

variable "conservar_datos" {
  type        = bool
  description = "Indica si se debe generar un snapshot final de RDS al destruir en el ambiente dev"
  default     = false
}

variable "snapshot_restauracion" {
  type        = string
  description = "Identificador de un snapshot RDS existente para restaurar la base de datos (null si es despliegue limpio)"
  default     = null
  nullable    = true
}

variable "db_name" {
  type        = string
  description = "Nombre lógico de la base de datos inicial dentro de RDS MySQL 8.0"
  default     = "appdb"
}

variable "db_username" {
  type        = string
  description = "Usuario maestro administrador para la instancia RDS MySQL 8.0"
  default     = "adminuser"
}

variable "db_master_password" {
  type        = string
  description = "Contraseña maestra opcional para RDS MySQL (si está vacía se genera con random_password)"
  default     = ""
  sensitive   = true
}

# ==============================================================================
# VARIABLES DE PARAMETRIZACION AVANZADA (EFT - ITEM II)
# ==============================================================================
variable "instance_type_override" {
  type        = string
  description = "Sobrescribe opcionalmente el tipo de instancia EC2 definido en local.config (ej. t3.small)"
  default     = null
  nullable    = true

  validation {
    condition     = var.instance_type_override == null ? true : contains(["t3.micro", "t3.small", "t3.medium"], var.instance_type_override)
    error_message = "instance_type_override debe ser null, 't3.micro', 't3.small' o 't3.medium'."
  }
}

variable "rds_instance_class_override" {
  type        = string
  description = "Sobrescribe opcionalmente la clase de instancia RDS MySQL (ej. db.t3.small)"
  default     = null
  nullable    = true

  validation {
    condition     = var.rds_instance_class_override == null ? true : contains(["db.t3.micro", "db.t3.small", "db.t3.medium"], var.rds_instance_class_override)
    error_message = "rds_instance_class_override debe ser null, 'db.t3.micro', 'db.t3.small' o 'db.t3.medium'."
  }
}

variable "ssh_cidr_override" {
  type        = string
  description = "CIDR administrativo opcional para acceso SSH:22/MySQL:3306 (si es null se usa la IP pública actual)"
  default     = null
  nullable    = true

  validation {
    condition     = var.ssh_cidr_override == null ? true : (can(cidrhost(var.ssh_cidr_override, 0)) && can(cidrnetmask(var.ssh_cidr_override)))
    error_message = "ssh_cidr_override debe ser null o un bloque CIDR IPv4 válido (ej. 186.10.20.30/32)."
  }
}

variable "extra_tags" {
  type        = map(string)
  description = "Etiquetas adicionales inyectadas transversalmente mediante merge() en todos los recursos"
  default     = {}
}
