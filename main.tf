terraform {
  required_providers {
    vkcs = {
      source  = "vk-cs/vkcs"
      version = ">= 0.7.0"
    }
  }
}

provider "vkcs" {
  username   = var.vkcs_username
  password   = var.vkcs_password
  project_id = var.vkcs_project_id
  region     = "RegionOne"
}

variable "vkcs_username" { type = string }
variable "vkcs_password" {
  type      = string
  sensitive = true
}
variable "vkcs_project_id" { type = string }

# Получаем последнюю (latest) версию Kubernetes
data "vkcs_kubernetes_clustertemplate" "k8s_latest" {
  version = "latest"
}

# Выбираем минимальный flavor (1 vCPU, 2 GB RAM)
data "vkcs_compute_flavor" "minimal" {
  vcpus = 1
  ram   = 2048
}

data "vkcs_networking_network" "ext_net" {
  name = "ext-net"
}

resource "vkcs_networking_network" "k8s_net" {
  name = "k8s-single-net"
}

resource "vkcs_networking_subnet" "k8s_subnet" {
  name       = "k8s-single-subnet"
  network_id = vkcs_networking_network.k8s_net.id
  cidr       = "10.0.1.0/24"
}

resource "vkcs_networking_router" "k8s_router" {
  name                = "k8s-router"
  external_network_id = data.vkcs_networking_network.ext_net.id
}

resource "vkcs_networking_router_interface" "k8s_router_iface" {
  router_id = vkcs_networking_router.k8s_router.id
  subnet_id = vkcs_networking_subnet.k8s_subnet.id
}

# Single master Kubernetes кластер (1 мастер + 1 воркер, flavor 1-2)
resource "vkcs_kubernetes_cluster" "k8s_cluster" {
  name                = "k8s-single-master"
  cluster_template_id = data.vkcs_kubernetes_clustertemplate.k8s_latest.id
  master_flavor       = data.vkcs_compute_flavor.minimal.id
  master_count        = 1

  network_id          = vkcs_networking_network.k8s_net.id
  subnet_id           = vkcs_networking_subnet.k8s_subnet.id
  floating_ip_enabled = true

  depends_on = [vkcs_networking_router_interface.k8s_router_iface]
}

resource "vkcs_kubernetes_node_group" "worker_node" {
  name       = "worker-group-1"
  cluster_id = vkcs_kubernetes_cluster.k8s_cluster.id
  flavor_id  = data.vkcs_compute_flavor.minimal.id
  node_count = 1
}

# Установка addon cert-manager при помощи Terraform
data "vkcs_kubernetes_addon" "cert_manager" {
  cluster_id = vkcs_kubernetes_cluster.k8s_cluster.id
  name       = "cert-manager"
}

resource "vkcs_kubernetes_addon" "cert_manager" {
  cluster_id = vkcs_kubernetes_cluster.k8s_cluster.id
  addon_id   = data.vkcs_kubernetes_addon.cert_manager.id
  namespace  = "cert-manager"

  depends_on = [vkcs_kubernetes_node_group.worker_node]
}
