variable "name" {
  type        = string
  description = "Nombre del Security Group y valor para la etiqueta Name"
}

variable "description" {
  type        = string
  description = "Descripcion funcional del Security Group"
}

variable "vpc_id" {
  type        = string
  description = "ID de la VPC donde se crea el Security Group"
}

variable "ingress_rules" {
  type = list(object({
    description     = string
    from_port       = number
    to_port         = number
    protocol        = string
    cidr_blocks     = optional(list(string), null)
    security_groups = optional(list(string), null)
  }))
  description = "Lista de reglas de entrada (ingress) generadas dinamicamente"
  default     = []
}

variable "egress_rules" {
  type = list(object({
    description     = string
    from_port       = number
    to_port         = number
    protocol        = string
    cidr_blocks     = optional(list(string), null)
    security_groups = optional(list(string), null)
  }))
  description = "Lista de reglas de salida (egress) generadas dinamicamente"
  default = [
    {
      description = "Salida permitida hacia cualquier destino"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]
}

variable "tags" {
  type        = map(string)
  description = "Etiquetas corporativas comunes a aplicar al Security Group"
  default     = {}
}
