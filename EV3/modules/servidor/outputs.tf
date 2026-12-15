output "id" {
  value       = aws_instance.this.id
  description = "ID único de la instancia EC2 aprovisionada"
}

output "arn" {
  value       = aws_instance.this.arn
  description = "ARN (Amazon Resource Name) de la instancia EC2"
}

output "private_ip" {
  value       = aws_instance.this.private_ip
  description = "Dirección IP privada asignada a la instancia EC2"
}

output "public_ip" {
  value       = aws_instance.this.public_ip
  description = "Dirección IP pública asignada a la instancia EC2"
}
