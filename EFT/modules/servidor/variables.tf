variable "name" {
  type        = string
  description = "Nombre que identifica a la instancia EC2 y se asigna a su etiqueta Name"
}

variable "ami_id" {
  type        = string
  description = "Identificador de la AMI (Amazon Machine Image) a desplegar"
}

variable "instance_type" {
  type        = string
  description = "Tipo y tamaño de instancia EC2 (derivado según ambiente, ej. t3.micro o t3.small)"
}

variable "subnet_id" {
  type        = string
  description = "ID de la subred en la que se aprovisionará la interfaz primaria de la instancia EC2"
}

variable "vpc_security_group_ids" {
  type        = list(string)
  description = "Lista de IDs de Security Groups asignados a la instancia EC2"
}

variable "associate_public_ip_address" {
  type        = bool
  description = "Determina si la instancia recibe una dirección IP pública automáticamente"
  default     = true
}

variable "user_data" {
  type        = string
  description = "Script de inicialización (cloud-init / bash) generado mediante templatefile()"
  default     = ""
}

variable "tags" {
  type        = map(string)
  description = "Mapa de etiquetas corporativas heredadas para la instancia EC2"
  default     = {}
}
