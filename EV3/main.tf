# ==============================================================================
# CONFIGURACION DE PROVEEDORES
# ==============================================================================
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.tags_comunes
  }
}

provider "random" {}

provider "http" {}

# ==============================================================================
# DATA SOURCES (CON POSTCONDITION DE VALIDACION DE AMI)
# ==============================================================================
data "aws_region" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  lifecycle {
    postcondition {
      condition     = self.architecture == "x86_64"
      error_message = "La AMI obtenida para Ubuntu 24.04 debe ser de arquitectura x86_64."
    }
  }
}

data "http" "my_ip" {
  url = "https://checkip.amazonaws.com"
}

# ==============================================================================
# MODULO PUBLICO: VPC (terraform-aws-modules/vpc/aws)
# ==============================================================================
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = format("%s-vpc", local.prefijo)
  cidr = var.vpc_cidr

  azs              = local.azs_seleccionadas
  public_subnets   = local.public_subnets
  private_subnets  = local.private_subnets
  database_subnets = local.database_subnets

  create_database_subnet_group           = false
  create_database_subnet_route_table     = var.crear_subred_datos
  create_database_internet_gateway_route = var.crear_subred_datos && !local.es_prod

  enable_nat_gateway      = local.es_prod
  single_nat_gateway      = local.es_prod
  map_public_ip_on_launch = true

  tags = local.tags_comunes
}

# ==============================================================================
# SECURITY GROUPS (CON BLOQUE DYNAMIC Y FILTRADO CONDICIONAL POR AMBIENTE)
# ==============================================================================
resource "aws_security_group" "alb_sg" {
  name        = format("%s-alb-sg", local.prefijo)
  description = "Reglas HTTP de entrada y salida para los Application Load Balancers"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "Trafico HTTP publico hacia el ALB"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Salida permitida hacia los Target Groups en la VPC"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags_comunes, {
    Name = format("%s-alb-sg", local.prefijo)
  })
}

resource "aws_security_group" "estatico_sg" {
  name        = format("%s-web-sg", local.prefijo)
  description = "Reglas dinamicas para servidor web estatico (HTTP desde ALB y SSH condicional en dev)"
  vpc_id      = module.vpc.vpc_id

  dynamic "ingress" {
    for_each = [
      for regla in local.reglas_seguridad_ec2 : regla
      if contains(regla.ambientes, var.environment)
    ]
    content {
      description     = ingress.value.descripcion
      from_port       = ingress.value.puerto
      to_port         = ingress.value.puerto
      protocol        = ingress.value.protocolo
      security_groups = ingress.value.use_alb_sg ? [aws_security_group.alb_sg.id] : null
      cidr_blocks     = length(ingress.value.cidr_blocks) > 0 ? ingress.value.cidr_blocks : null
    }
  }

  egress {
    description = "Salida a Internet para instalacion de paquetes"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags_comunes, {
    Name = format("%s-web-sg", local.prefijo)
  })
}

resource "aws_security_group" "backend_sg" {
  name        = format("%s-backend-sg", local.prefijo)
  description = "Reglas dinamicas para backends Docker (HTTP desde ALB y SSH condicional en dev)"
  vpc_id      = module.vpc.vpc_id

  dynamic "ingress" {
    for_each = local.reglas_ec2_filtradas
    content {
      description     = ingress.value.descripcion
      from_port       = ingress.value.puerto
      to_port         = ingress.value.puerto
      protocol        = ingress.value.protocolo
      security_groups = ingress.value.use_alb_sg ? [aws_security_group.alb_sg.id] : null
      cidr_blocks     = length(ingress.value.cidr_blocks) > 0 ? ingress.value.cidr_blocks : null
    }
  }

  egress {
    description = "Salida permitida para descargar dependencias y contenedores Docker"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags_comunes, {
    Name = format("%s-backend-sg", local.prefijo)
  })
}

resource "aws_security_group" "rds_sg" {
  name        = format("%s-rds-sg", local.prefijo)
  description = "Acceso MySQL:3306 desde backends y condicionalmente desde la IP del estudiante fuera de prod"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "Trafico MySQL:3306 desde las instancias backend Docker"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.backend_sg.id]
  }

  dynamic "ingress" {
    for_each = local.es_prod ? [] : [chomp(data.http.my_ip.response_body)]
    content {
      description = "Acceso MySQL:3306 desde la IP publica del estudiante (deshabilitado en prod)"
      from_port   = 3306
      to_port     = 3306
      protocol    = "tcp"
      cidr_blocks = ["${ingress.value}/32"]
    }
  }

  egress {
    description = "Salida permitida desde RDS"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags_comunes, {
    Name = format("%s-rds-sg", local.prefijo)
  })
}

# ==============================================================================
# APPLICATION LOAD BALANCERS & TARGET GROUPS (GESTION CON FOR_EACH)
# ==============================================================================
resource "aws_lb" "alb" {
  for_each = local.albs

  name               = each.value.nombre_alb
  internal           = false
  load_balancer_type = each.value.tipo_balanceo
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = module.vpc.public_subnets

  tags = merge(local.tags_comunes, {
    Name = each.value.nombre_alb
  })
}

resource "aws_lb_target_group" "tg" {
  for_each = local.albs

  name        = each.value.nombre_tg
  port        = each.value.puerto
  protocol    = "HTTP"
  vpc_id      = module.vpc.vpc_id
  target_type = "instance"

  health_check {
    path                = each.value.health_path
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(local.tags_comunes, {
    Name = each.value.nombre_tg
  })
}

resource "aws_lb_listener" "listener_http" {
  for_each = local.albs

  load_balancer_arn = aws_lb.alb[each.key].arn
  port              = each.value.puerto
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg[each.key].arn
  }
}

# ==============================================================================
# MODULO LOCAL: SERVIDOR WEB ESTATICO Y BACKENDS DOCKER (./modules/servidor)
# ==============================================================================
module "servidor_estatico" {
  source = "./modules/servidor"

  name                        = format("%s-estatico", local.prefijo)
  ami_id                      = data.aws_ami.ubuntu.id
  instance_type               = local.instance_type
  subnet_id                   = module.vpc.public_subnets[0]
  vpc_security_group_ids      = [aws_security_group.estatico_sg.id]
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/templates/estatico_user_data.sh.tftpl", {
    ambiente_upper  = upper(var.environment)
    integrantes_str = local.integrantes_str
    empresa_titulo  = title(trimspace(var.empresa))
    proyecto_titulo = title(trimspace(var.proyecto))
    prefijo         = local.prefijo
    vpc_cidr        = var.vpc_cidr
    alb_nombre      = local.albs["estatico"].nombre_alb
  })

  tags = local.tags_comunes
}

resource "aws_lb_target_group_attachment" "attachment_estatico" {
  target_group_arn = aws_lb_target_group.tg["estatico"].arn
  target_id        = module.servidor_estatico.id
  port             = 80
}

module "servidor_backend" {
  count  = local.backend_count
  source = "./modules/servidor"

  name          = format("%s-backend-%d", local.prefijo, count.index + 1)
  ami_id        = data.aws_ami.ubuntu.id
  instance_type = local.instance_type
  subnet_id = (
    local.es_prod
    ? module.vpc.private_subnets[count.index % length(module.vpc.private_subnets)]
    : module.vpc.public_subnets[count.index % length(module.vpc.public_subnets)]
  )
  vpc_security_group_ids      = [aws_security_group.backend_sg.id]
  associate_public_ip_address = !local.es_prod

  user_data = templatefile("${path.module}/templates/backend_user_data.sh.tftpl", {
    ambiente_upper  = upper(var.environment)
    integrantes_str = local.integrantes_str
    prefijo         = local.prefijo
    backend_index   = tostring(count.index + 1)
  })

  tags = local.tags_comunes
}

resource "aws_lb_target_group_attachment" "attachment_backend" {
  count            = local.backend_count
  target_group_arn = aws_lb_target_group.tg["backend"].arn
  target_id        = module.servidor_backend[count.index].id
  port             = 80
}

# ==============================================================================
# CAPA DE PERSISTENCIA: RDS MYSQL 8.0 (PROTECCION Y SNAPSHOT CONDICIONAL)
# ==============================================================================
resource "random_password" "db_password" {
  length           = 16
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "random_id" "snapshot_suffix" {
  byte_length = 4
}

resource "aws_db_subnet_group" "mysql" {
  name       = format("%s-rds-subnets", local.prefijo)
  subnet_ids = var.crear_subred_datos ? module.vpc.database_subnets : module.vpc.public_subnets

  tags = merge(local.tags_comunes, {
    Name = format("%s-rds-subnets", local.prefijo)
  })
}

resource "aws_db_instance" "mysql" {
  identifier                = format("%s-mysql", local.prefijo)
  engine                    = "mysql"
  engine_version            = "8.0"
  instance_class            = local.rds_instance_class
  allocated_storage         = 20
  db_name                   = local.restaurando_snapshot ? null : var.db_name
  username                  = local.restaurando_snapshot ? null : var.db_username
  password                  = var.db_master_password != "" ? var.db_master_password : random_password.db_password.result
  db_subnet_group_name      = aws_db_subnet_group.mysql.name
  vpc_security_group_ids    = [aws_security_group.rds_sg.id]
  publicly_accessible       = local.rds_publicly_acc
  multi_az                  = local.rds_multi_az
  backup_retention_period   = local.backup_retention_period
  deletion_protection       = local.rds_deletion_prot
  skip_final_snapshot       = local.skip_final_snapshot
  final_snapshot_identifier = local.skip_final_snapshot ? null : replace(format("%s-final-%s", local.prefijo, random_id.snapshot_suffix.hex), "_", "-")
  snapshot_identifier       = local.restaurando_snapshot ? var.snapshot_restauracion : null

  lifecycle {
    precondition {
      condition     = !local.es_prod || (local.instance_type != "t3.micro" && var.crear_subred_datos)
      error_message = "El ambiente prod no puede utilizar instancias t3.micro ni omitir las subredes dedicadas de datos."
    }

    postcondition {
      condition     = self.deletion_protection == local.rds_deletion_prot && self.multi_az == local.rds_multi_az
      error_message = "La configuracion de deletion_protection y Multi-AZ del RDS no coincide con las politicas del ambiente."
    }
  }

  tags = merge(local.tags_comunes, {
    Name = format("%s-mysql", local.prefijo)
  })
}

# ==============================================================================
# MONITOREO CONDICIONAL (HABILITADO CON count = local.es_prod ? 1 : 0)
# ==============================================================================
resource "aws_cloudwatch_metric_alarm" "rds_cpu_alta" {
  count = local.es_prod ? 1 : 0

  alarm_name          = format("%s-rds-cpu-alta", local.prefijo)
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Alerta de utilizacion alta de CPU en RDS MySQL en ambiente prod"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.mysql.identifier
  }

  tags = merge(local.tags_comunes, {
    Name = format("%s-rds-cpu-alta", local.prefijo)
  })
}
