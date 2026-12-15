locals {
  # ============================================================================
  # ESTANDARIZACION DE NOMBRES Y ETIQUETAS (FUNCIONES DE CADENA Y COLECCION)
  # ============================================================================
  empresa_limpia  = replace(lower(trimspace(var.empresa)), " ", "-")
  proyecto_limpio = replace(lower(trimspace(var.proyecto)), " ", "-")
  prefijo         = format("%s-%s-%s", local.empresa_limpia, local.proyecto_limpio, lower(var.environment))

  integrantes_titulados = [for integrante in var.integrantes : title(trimspace(integrante))]
  integrantes_str       = join(" - ", local.integrantes_titulados)

  tags_base = {
    Environment = upper(var.environment)
    Owner       = local.integrantes_str
    Project     = title(trimspace(var.proyecto))
    Asignatura  = "AUY1103"
  }

  tags_comunes = merge(local.tags_base, {
    ManagedBy = "Terraform"
    Prefijo   = local.prefijo
  }, var.extra_tags)

  # ============================================================================
  # PARAMETRIZACION CONDICIONAL Y MATRIZ POR AMBIENTE (local.config + lookup)
  # ============================================================================
  es_prod = var.environment == "prod"
  es_dev  = var.environment == "dev"

  config = {
    dev = {
      backend_count           = 2
      instance_type           = "t3.micro"
      rds_instance_class      = "db.t3.micro"
      backup_retention_period = 1
    }
    qa = {
      backend_count           = 3
      instance_type           = "t3.micro"
      rds_instance_class      = "db.t3.micro"
      backup_retention_period = 3
    }
    prod = {
      backend_count           = 4
      instance_type           = "t3.small"
      rds_instance_class      = "db.t3.small"
      backup_retention_period = 7
    }
  }

  env_config              = lookup(local.config, var.environment, local.config["dev"])
  backend_count           = lookup(local.env_config, "backend_count", 2)
  instance_type           = coalesce(var.instance_type_override, lookup(local.env_config, "instance_type", "t3.micro"))
  rds_instance_class      = coalesce(var.rds_instance_class_override, lookup(local.env_config, "rds_instance_class", "db.t3.micro"))
  backup_retention_period = lookup(local.env_config, "backup_retention_period", 1)
  admin_cidr              = coalesce(var.ssh_cidr_override, format("%s/32", chomp(data.http.my_ip.response_body)))

  # Condiciones de proteccion y persistencia en RDS
  restaurando_snapshot = try(coalesce(var.snapshot_restauracion, ""), "") != ""
  skip_final_snapshot  = !(local.es_prod || var.environment == "qa" || var.conservar_datos)
  rds_multi_az         = local.es_prod ? true : false
  rds_deletion_prot    = local.es_prod ? true : false
  rds_publicly_acc     = local.es_prod ? false : true

  # ============================================================================
  # CALCULO DINAMICO DE ZONAS Y SUBREDES (slice, cidrsubnet, cidrhost, for)
  # ============================================================================
  azs_seleccionadas = slice(data.aws_availability_zones.available.names, 0, var.cantidad_zonas)

  public_subnets   = [for i in range(var.cantidad_zonas) : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnets  = [for i in range(var.cantidad_zonas) : cidrsubnet(var.vpc_cidr, 8, i + 10)]
  database_subnets = var.crear_subred_datos ? [for i in range(var.cantidad_zonas) : cidrsubnet(var.vpc_cidr, 8, i + 20)] : []

  vpc_router_ip   = cidrhost(var.vpc_cidr, 1)
  public_gateways = [for s in local.public_subnets : cidrhost(s, 1)]

  # ============================================================================
  # BALANCEADORES Y TARGET GROUPS (LIMITE 32 CARACTERES CON substr)
  # ============================================================================
  albs = {
    "estatico" = {
      nombre_alb    = trim(substr(format("%s-alb-web", local.prefijo), 0, 32), "-")
      nombre_tg     = trim(substr(format("%s-tg-web", local.prefijo), 0, 32), "-")
      puerto        = 80
      health_path   = "/"
      tipo_balanceo = "application"
    }
    "backend" = {
      nombre_alb    = trim(substr(format("%s-alb-api", local.prefijo), 0, 32), "-")
      nombre_tg     = trim(substr(format("%s-tg-api", local.prefijo), 0, 32), "-")
      puerto        = 80
      health_path   = "/"
      tipo_balanceo = "application"
    }
  }

  alb_keys = toset(keys(local.albs))

  # ============================================================================
  # REGLAS DE SEGURIDAD FILTRADAS POR AMBIENTE (for ... if contains)
  # ============================================================================
  reglas_seguridad_ec2 = [
    {
      nombre      = "http-desde-alb"
      puerto      = 80
      protocolo   = "tcp"
      cidr_blocks = []
      use_alb_sg  = true
      ambientes   = ["dev", "qa", "prod"]
      descripcion = "Trafico HTTP:80 exclusivamente desde el Security Group del ALB"
    },
    {
      nombre      = "ssh-administracion"
      puerto      = 22
      protocolo   = "tcp"
      cidr_blocks = [local.admin_cidr]
      use_alb_sg  = false
      ambientes   = ["dev"]
      descripcion = "Regla de administracion SSH:22 desde la IP del estudiante (solo dev)"
    }
  ]

  reglas_ec2_filtradas = [
    for regla in local.reglas_seguridad_ec2 : regla
    if contains(regla.ambientes, var.environment)
  ]
}
