# -------------------------------
# Namespace for Microservices
# -------------------------------
resource "kubernetes_namespace" "microservices" {
  metadata {
    name = var.namespace
  }
}

# -------------------------------
# Helm Release for AWS Load Balancer Controller
# -------------------------------
resource "helm_release" "alb_ingress" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  namespace  = "kube-system"
  timeout    = 600

  set = [
    {
      name  = "clusterName"
      value = aws_eks_cluster.eks.name
    },
    {
      name  = "serviceAccount.create"
      value = "false"
    },
    {
      name  = "serviceAccount.name"
      value = kubernetes_service_account.alb_sa.metadata[0].name
    },
    {
      name  = "region"
      value = "us-east-2"
    },
    {
      name  = "vpcId"
      value = aws_vpc.eks_vpc.id
    }
  ]
}

# -------------------------------
# User Service Deployment
# -------------------------------
resource "kubernetes_deployment" "user_service" {
  metadata {
    name      = "user-service"
    namespace = var.namespace
  }
  spec {
    replicas = 2
    selector {
      match_labels = { app = "user-service" }
    }
    template {
      metadata { labels = { app = "user-service" } }
      spec {
        container {
          image = "nginx:latest"
          name  = "user-service"
          port { container_port = 80 }
        }
      }
    }
  }
}

# -------------------------------
# User Service
# -------------------------------
resource "kubernetes_service" "user_service" {
  metadata {
    name      = "user-service"
    namespace = var.namespace
  }
  spec {
    selector = { app = "user-service" }
    port {
      port        = 80
      target_port = 80
    }
    type = "ClusterIP"
  }
}

# -------------------------------
# Order Service Deployment
# -------------------------------
resource "kubernetes_deployment" "order_service" {
  metadata {
    name      = "order-service"
    namespace = var.namespace
  }
  spec {
    replicas = 2
    selector {
      match_labels = { app = "order-service" }
    }
    template {
      metadata { labels = { app = "order-service" } }
      spec {
        container {
          image = "nginx:latest"
          name  = "order-service"
          port { container_port = 80 }
        }
      }
    }
  }
}

# -------------------------------
# Order Service
# -------------------------------
resource "kubernetes_service" "order_service" {
  metadata {
    name      = "order-service"
    namespace = var.namespace
  }
  spec {
    selector = { app = "order-service" }
    port {
      port        = 80
      target_port = 80
    }
    type = "ClusterIP"
  }
}

# -------------------------------
# Ingress for Microservices
# -------------------------------
resource "kubernetes_ingress_v1" "microservices_ingress" {
  depends_on = [helm_release.alb_ingress]

  metadata {
    name      = "microservices-ingress"
    namespace = var.namespace
    annotations = {
      "kubernetes.io/ingress.class"           = "alb"
      "alb.ingress.kubernetes.io/scheme"      = "internet-facing"
      "alb.ingress.kubernetes.io/target-type" = "ip"
    }
  }

  spec {
    rule {
      http {
        path {
          path      = "/user"
          path_type = "Prefix"
          backend {
            service {
              name = kubernetes_service.user_service.metadata[0].name
              port { number = 80 }
            }
          }
        }
        path {
          path      = "/order"
          path_type = "Prefix"
          backend {
            service {
              name = kubernetes_service.order_service.metadata[0].name
              port { number = 80 }
            }
          }
        }
      }
    }
  }
}

# -------------------------------
# Pod Disruption Budgets
# -------------------------------
resource "kubernetes_pod_disruption_budget_v1" "user_pdb" {
  metadata {
    name      = "user-pdb"
    namespace = var.namespace
  }
  spec {
    min_available = 1
    selector { match_labels = { app = "user-service" } }
  }
}

resource "kubernetes_pod_disruption_budget_v1" "order_pdb" {
  metadata {
    name      = "order-pdb"
    namespace = var.namespace
  }
  spec {
    min_available = 1
    selector { match_labels = { app = "order-service" } }
  }
}

# -------------------------------
# Horizontal Pod Autoscalers
# -------------------------------
resource "kubernetes_horizontal_pod_autoscaler" "user_hpa" {
  metadata {
    name      = "user-hpa"
    namespace = var.namespace
  }
  spec {
    max_replicas = 5
    min_replicas = 2
    scale_target_ref {
      kind        = "Deployment"
      name        = kubernetes_deployment.user_service.metadata[0].name
      api_version = "apps/v1"
    }
    target_cpu_utilization_percentage = 50
  }
}

resource "kubernetes_horizontal_pod_autoscaler" "order_hpa" {
  metadata {
    name      = "order-hpa"
    namespace = var.namespace
  }
  spec {
    max_replicas = 5
    min_replicas = 2
    scale_target_ref {
      kind        = "Deployment"
      name        = kubernetes_deployment.order_service.metadata[0].name
      api_version = "apps/v1"
    }
    target_cpu_utilization_percentage = 50
  }
}