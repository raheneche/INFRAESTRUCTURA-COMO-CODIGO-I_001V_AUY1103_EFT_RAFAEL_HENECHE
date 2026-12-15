output "prefijo_estandarizado" {
  value       = local.prefijo
  description = "Prefijo corporativo estandarizado generado con lower(), format() y replace()"
}

output "alb_estatico_dns" {
  value       = aws_lb.alb["estatico"].dns_name
  description = "DNS público del Application Load Balancer del sitio web estático"
}

output "alb_backend_dns" {
  value       = aws_lb.alb["backend"].dns_name
  description = "DNS público del Application Load Balancer para los backends Docker"
}

output "alb_nombres_configurados" {
  value       = { for k, v in local.albs : k => v.nombre_alb }
  description = "Mapa de nombres de ALB truncados a máximo 32 caracteres con substr()"
}

output "estatico_instance_id" {
  value       = module.servidor_estatico.id
  description = "ID de la instancia EC2 del servidor web estático"
}

output "backend_instance_ids" {
  value       = [for b in module.servidor_backend : b.id]
  description = "Lista de IDs de las instancias EC2 backend Docker creadas según la matriz de ambiente"
}

output "rds_endpoint" {
  value       = aws_db_instance.mysql.endpoint
  description = "Endpoint de conexión al motor RDS MySQL 8.0"
}

output "rds_snapshot_final_esperado" {
  value       = local.skip_final_snapshot ? format("Snapshot final deshabilitado en %s (conservar_datos = %s)", var.environment, tostring(var.conservar_datos)) : aws_db_instance.mysql.final_snapshot_identifier
  description = "Identificador del snapshot final configurado o mensaje de estado condicional"
}

output "db_password" {
  value       = random_password.db_password.result
  description = "Contraseña maestra generada para RDS MySQL"
  sensitive   = true
}

output "vpc_id" {
  value       = module.vpc.vpc_id
  description = "Identificador de la VPC aprovisionada"
}

output "nat_gateway_public_ips" {
  value       = local.es_prod ? module.vpc.nat_public_ips : [format("NAT deshabilitado en %s", var.environment)]
  description = "IP pública del NAT Gateway en prod o mensaje informativo en dev/qa"
}

output "subredes_publicas_detalle" {
  value = {
    for idx, cidr in local.public_subnets :
    format("az-%d (%s)", idx + 1, local.azs_seleccionadas[idx]) => {
      cidr_subred = cidr
      gateway_ip  = cidrhost(cidr, 1)
    }
  }
  description = "Detalle calculado con cidrsubnet() y cidrhost() de las subredes públicas por zona"
}

output "subredes_datos" {
  value       = var.crear_subred_datos ? module.vpc.database_subnets : [format("Subredes de datos deshabilitadas en %s", var.environment)]
  description = "Subredes de datos creadas condicionalmente según var.crear_subred_datos"
}

output "alarma_rds_arn" {
  value       = local.es_prod ? aws_cloudwatch_metric_alarm.rds_cpu_alta[0].arn : format("Alarma CloudWatch deshabilitada en %s (activa solo en prod)", var.environment)
  description = "ARN de la alarma de CloudWatch en prod o mensaje condicional sin error de índice"
}

output "resumen_parametros_ambiente" {
  value = jsonencode({
    ambiente                = upper(var.environment)
    backends                = local.backend_count
    instance_type           = local.instance_type
    zonas                   = length(local.azs_seleccionadas)
    nat_gateway             = local.es_prod
    rds_multi_az            = local.rds_multi_az
    rds_deletion_protection = local.rds_deletion_prot
    backup_retention_days   = local.backup_retention_period
    skip_final_snapshot     = local.skip_final_snapshot
    reglas_ec2_activas      = [for r in local.reglas_ec2_filtradas : r.nombre]
  })
  description = "Resumen JSON de parámetros derivados dinámicamente para el ambiente actual"
}

output "security_group_ids" {
  value = {
    alb     = module.alb_sg.id
    web     = module.estatico_sg.id
    backend = module.backend_sg.id
    rds     = module.rds_sg.id
  }
  description = "IDs de los Security Groups gestionados mediante el modulo ./modules/security"
}
