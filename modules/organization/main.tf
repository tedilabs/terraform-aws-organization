locals {
  metadata = {
    package = "terraform-aws-organization"
    version = trimspace(file("${path.module}/../../VERSION"))
    module  = basename(path.module)
    name    = var.name
  }
  module_tags = var.module_tags_enabled ? {
    "module.terraform.io/package"   = local.metadata.package
    "module.terraform.io/version"   = local.metadata.version
    "module.terraform.io/name"      = local.metadata.module
    "module.terraform.io/full-name" = "${local.metadata.package}/${local.metadata.module}"
    "module.terraform.io/instance"  = local.metadata.name
  } : {}
}

data "aws_default_tags" "this" {}

locals {
  service_linked_roles = {
    "eks.amazonaws.com" = {
      service = "dashboard.eks.amazonaws.com"
      name    = "AWSServiceRoleForAmazonEKSDashboard"
    }
  }
  individual_trusted_accesses = toset([
    # INFO: Use the CloudFormation StackSets `activate-organizations-access` API
    "member.org.stacksets.cloudformation.amazonaws.com",
    # INFO: Use the AWS Health `enable-health-service-access-for-organization` API
    "health.amazonaws.com",
    # INFO: Using the IPAM `EnableIpamOrganizationAdminAccount` API, automatically grant trusted access to IPAM
    "ipam.amazonaws.com",
    # INFO: Use the Network Manager `start-organization-service-access-update` API
    "networkmanager.amazonaws.com",
    "notifications.amazonaws.com",
    "ram.amazonaws.com",
    "servicecatalog.amazonaws.com",
    "servicequotas.amazonaws.com",
    # INFO: Use the Well Architected Tool `update-global-settings` API
    "wellarchitected.amazonaws.com",
  ])
  # INFO: confirmed service principals
  # - `access-analyzer.amazonaws.com`
  # - `account.amazonaws.com`
  # - `aidevops.amazonaws.com`
  # - `auditmanager.amazonaws.com`
  # - `aws-artifact-account-sync.amazonaws.com`
  # - `billing-cost-management.amazonaws.com`
  # - `cloudtrail.amazonaws.com`
  # - `compute-optimizer.amazonaws.com`
  # - `config.amazonaws.com`
  # - `config-multiaccountsetup.amazonaws.com`
  # - `cost-optimization-hub.bcm.amazonaws.com`
  # - `detective.amazonaws.com`
  # - `eks.amazonaws.com`
  # - `fms.amazonaws.com`
  # - `inspector2.amazonaws.com`
  # - `macie.amazonaws.com`
  # - `reporting.trustedadvisor.amazonaws.com`
  # - `resource-explorer-2.amazonaws.com`
  # - `securityhub.amazonaws.com`
  # - `ssm.amazonaws.com`
  # - `sso.amazonaws.com`
  # - `storage-lens.s3.amazonaws.com`
  # - `tagpolicies.tag.amazonaws.com`
  organization_managed_trusted_accesses = setsubtract(
    var.trusted_access_enabled_service_principals,
    local.individual_trusted_accesses
  )
}

locals {
  tags = merge(
    {
      "Name" = local.metadata.name
    },
    local.module_tags,
    var.tags,
  )
  default_tags = data.aws_default_tags.this.tags

  indirect_managed_tags = merge(
    local.tags,
    local.default_tags,
  )
}


###################################################
# Organization
###################################################

# INFO: Not supported attributes
# - 'aws_service_access_principals' (Use individual resources for trusted access instead)
resource "aws_organizations_organization" "this" {
  feature_set          = var.all_features_enabled ? "ALL" : "CONSOLIDATED_BILLING"
  enabled_policy_types = var.enabled_policy_types

  lifecycle {
    precondition {
      condition     = !(length(var.trusted_access_enabled_service_principals) > 0) || var.all_features_enabled
      error_message = "`all_features_enabled` must be `true` to enable trusted accesses."
    }
    precondition {
      condition     = !(length(var.enabled_policy_types) > 0) || var.all_features_enabled
      error_message = "`all_features_enabled` must be `true` to enable policy types."
    }
    ignore_changes = [
      aws_service_access_principals,
    ]
  }
}

resource "aws_organizations_tag" "this" {
  for_each = {
    for key, value in local.indirect_managed_tags :
    key => value
  }

  resource_id = aws_organizations_organization.this.roots[0].id
  key         = each.key
  value       = each.value
}


###################################################
# AWS Managed Policies
###################################################

resource "aws_organizations_policy_attachment" "this" {
  for_each = var.policies

  target_id = aws_organizations_organization.this.roots[0].id
  policy_id = each.value

  skip_destroy = false
}


###################################################
# Organization-Managed Trusted Accesses
###################################################

resource "aws_organizations_aws_service_access" "this" {
  for_each = local.organization_managed_trusted_accesses

  service_principal = each.key
}


###################################################
# Individual Trusted Accesses
###################################################

resource "aws_notifications_organizations_access" "this" {
  count = contains(var.trusted_access_enabled_service_principals, "notifications.amazonaws.com") ? 1 : 0

  enabled = true
}

resource "aws_ram_sharing_with_organization" "this" {
  count = contains(var.trusted_access_enabled_service_principals, "ram.amazonaws.com") ? 1 : 0
}

resource "aws_servicecatalog_organizations_access" "this" {
  count = contains(var.trusted_access_enabled_service_principals, "servicecatalog.amazonaws.com") ? 1 : 0

  enabled = true
}

resource "aws_servicequotas_template_association" "this" {
  count = contains(var.trusted_access_enabled_service_principals, "servicequotas.amazonaws.com") ? 1 : 0

  skip_destroy = false
}


###################################################
# Service-linked IAM Roles
###################################################

module "service_linked_role" {
  source  = "tedilabs/account/aws//modules/iam-service-linked-role"
  version = "~> 0.35.0"

  for_each = {
    for service_principal, role in local.service_linked_roles :
    service_principal => role
    if contains(var.trusted_access_enabled_service_principals, service_principal)
  }

  aws_service         = each.value.service
  description         = "Service-linked role for ${each.key} created by Terraform."
  module_tags_enabled = false

  tags = merge(
    {
      "Name" = each.value.name
    },
    local.module_tags,
    var.tags,
  )

  telemetry = {
    enabled = false
  }
}
