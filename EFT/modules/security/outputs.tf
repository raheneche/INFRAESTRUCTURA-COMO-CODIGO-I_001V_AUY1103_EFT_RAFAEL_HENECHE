output "id" {
  value       = aws_security_group.this.id
  description = "ID del Security Group creado"
}

output "arn" {
  value       = aws_security_group.this.arn
  description = "ARN del Security Group creado"
}

output "name" {
  value       = aws_security_group.this.name
  description = "Nombre del Security Group creado"
}
