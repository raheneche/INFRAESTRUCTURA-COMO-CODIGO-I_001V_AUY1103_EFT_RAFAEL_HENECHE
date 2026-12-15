# AUY1103 — Evaluación Final Transversal (EFT)
**Infraestructura como Código I | Ejecución Práctica Individual (40%)**

- **Estudiante:** Rafael Heneche (`ra.heneche@duocuc.cl`)
- **Docente:** Juan Carlos
- **Entorno Cloud:** AWS Academy Learner Lab (`us-east-1`, Cuenta `820630621060`)
- **Herramientas:** Terraform `v1.17.3` | AWS CLI `v2.44.0` | `hashicorp/aws ~> 6.0` (`v6.69.1`) | `hashicorp/random ~> 3.6` | `hashicorp/http ~> 3.4`
- **Módulo Público:** `terraform-aws-modules/vpc/aws` (`~> 5.0`, resuelta a `v5.21.0`)

---

## Estructura del Repositorio

```text
AUY1103-EFT-GitHub/
├── .gitignore
├── README.md
├── Informe_Final_Transversal_AUY1103_Rafael_Heneche.docx
├── EV3/                               # Tiempo 1: Proyecto base del portafolio semestral
│   ├── terraform.tf                   # Versiones de Terraform y providers fijadas
│   ├── main.tf                        # Infraestructura multicapa base (VPC, ALBs, EC2, RDS)
│   ├── variables.tf                   # Variables con bloques validation
│   ├── locals.tf                      # Funciones built-in y matriz por ambiente
│   ├── outputs.tf                     # Salidas condicionales y resumen JSON
│   ├── dev.tfvars / qa.tfvars / prod.tfvars
│   ├── .terraform.lock.hcl
│   ├── modules/servidor/              # Modulo local reutilizable para instancias EC2
│   ├── templates/                     # Plantillas user_data (.tftpl) para Nginx y Docker
│   └── evidencias/                    # Salidas de init, validate, plan, apply, output, HTTP y AWS CLI
└── EFT/                               # Tiempo 2: Evolucion modular, backend S3 y parametrizacion
    ├── terraform.tf                   # Configuracion parcial de backend "s3" {}
    ├── backend.hcl                    # Parametros del backend remoto S3 (encrypt + use_lockfile)
    ├── main.tf                        # Integracion de module.vpc y 4 instancias de ./modules/security
    ├── variables.tf                   # Variables originales + *_override (region, instancias, CIDR, tags)
    ├── locals.tf                      # Logica con coalesce(), lookup(), merge(), cidrsubnet(), substr()
    ├── outputs.tf                     # Outputs originales + security_group_ids
    ├── dev.tfvars / qa.tfvars / prod.tfvars / tiempo2.tfvars
    ├── .terraform.lock.hcl
    ├── modules/
    │   ├── servidor/                  # Modulo local EC2 (Nginx y backends Docker)
    │   └── security/                  # Modulo nuevo EFT con dynamic ingress/egress
    ├── templates/
    └── evidencias/                    # Logs reales de migracion S3, state mv, drift, TF_LOG=DEBUG y destroy
        └── capturas/                  # Capturas web en vivo y Consola AWS consistentes
```

---

## Arquitectura Desplegada

1. **Red (`terraform-aws-modules/vpc/aws v5.21.0`):** VPC `10.10.0.0/16` en 2 AZs (`us-east-1a`, `us-east-1b`) con 6 subredes calculadas dinámicamente mediante `cidrsubnet()` (2 públicas, 2 privadas y 2 de datos).
2. **Balanceo y Cómputo (`./modules/servidor` + `for_each`/`count`):**
   - 2 Application Load Balancers (`duoc-eval3-dev-alb-web` y `duoc-eval3-dev-alb-api`) con nombres acotados a 32 caracteres mediante `trim(substr(format(...), 0, 32), "-")`.
   - 1 instancia EC2 `t3.micro` con Nginx estático (`templatefile()`).
   - 2 instancias EC2 `t3.micro` con contenedores Docker balanceados por Round-Robin.
3. **Persistencia:** Instancia RDS MySQL 8.0 (`db.t3.micro`) con contraseña generada por `random_password` y grupo de subredes dedicado.
4. **Seguridad Modular (`./modules/security`):** 4 Security Groups (`alb_sg`, `estatico_sg`, `backend_sg`, `rds_sg`) refactorizados mediante bloques `dynamic` y migrados en el estado sin recreación (`terraform state mv`).
5. **Estado Remoto:** Backend S3 en `s3://auy1103-eft-tfstate-820630621060/eft/dev/terraform.tfstate` con versionado habilitado, cifrado en reposo (`encrypt = true`) y bloqueo nativo S3 (`use_lockfile = true`).

---

## Reproducción Paso a Paso (Ejecución Práctica)

### Prerrequisitos
- Terraform `>= 1.10`
- AWS CLI v2 configurado con credenciales temporales de AWS Academy (`us-east-1`)

### Tiempo 1 — Despliegue Base (`EV3/`)
```powershell
terraform -chdir=EV3 init
terraform -chdir=EV3 validate
terraform -chdir=EV3 plan -var-file="dev.tfvars" -out=tfplan
terraform -chdir=EV3 apply tfplan
terraform -chdir=EV3 output
```

### Tiempo 2 — Backend Remoto S3, Refactorización y Mejoras (`EFT/`)
```powershell
# 1. Crear bucket S3 con versionado y bloqueo publico
aws s3 mb s3://auy1103-eft-tfstate-820630621060 --region us-east-1
aws s3api put-bucket-versioning --bucket auy1103-eft-tfstate-820630621060 --versioning-configuration Status=Enabled

# 2. Copiar estado local de EV3 a EFT y migrar hacia backend S3
Copy-Item EV3/terraform.tfstate EFT/terraform.tfstate
terraform -chdir=EFT init -backend-config="backend.hcl" -migrate-state -force-copy

# 3. Mover los 4 Security Groups hacia ./modules/security sin recrear recursos
terraform -chdir=EFT state mv aws_security_group.alb_sg module.alb_sg.aws_security_group.this
terraform -chdir=EFT state mv aws_security_group.estatico_sg module.estatico_sg.aws_security_group.this
terraform -chdir=EFT state mv aws_security_group.backend_sg module.backend_sg.aws_security_group.this
terraform -chdir=EFT state mv aws_security_group.rds_sg module.rds_sg.aws_security_group.this

# 4. Planificar y aplicar parametrizacion de Tiempo 2 (etiquetas Evaluacion=EFT, Modalidad=Individual)
terraform -chdir=EFT plan -var-file="dev.tfvars" -var-file="tiempo2.tfvars" -out=tfplan_t2
terraform -chdir=EFT apply tfplan_t2
```

### Pruebas de Drift, Debugging y Cierre (`EFT/`)
```powershell
# Deteccion y reconciliacion de drift
aws ec2 create-tags --resources <ALB_SG_ID> --tags Key=Evaluacion,Value=MANUAL-DRIFT
terraform -chdir=EFT plan -refresh-only -var-file="dev.tfvars" -var-file="tiempo2.tfvars"
terraform -chdir=EFT apply -auto-approve -var-file="dev.tfvars" -var-file="tiempo2.tfvars"

# Trazas de depuracion
$env:TF_LOG = "DEBUG"
terraform -chdir=EFT validate

# Desmantelamiento completo del ciclo de vida
terraform -chdir=EFT destroy -auto-approve -var-file="dev.tfvars" -var-file="tiempo2.tfvars"
```
