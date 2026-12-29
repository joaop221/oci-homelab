output "cluster_id" {
  value = oci_containerengine_cluster.main.id
}

output "cluster_api_endpoint" {
  value = var.cluster_api_private ? oci_containerengine_cluster.main.endpoints[0].private_endpoint : oci_containerengine_cluster.main.endpoints[0].public_endpoint
}

output "kubeconfig_command" {
  value = "oci ce cluster create-kubeconfig --cluster-id ${oci_containerengine_cluster.main.id} --file ~/.kube/config --region ${var.region} --token-version 2.0.0"
}
