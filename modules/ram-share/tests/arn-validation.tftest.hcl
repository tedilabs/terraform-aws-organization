mock_provider "aws" {
}

mock_provider "telemetry" {}

variables {
  name           = "arn-test"
  region         = "us-east-1"
  telemetry      = { enabled = false }
  resource_group = { enabled = false }
}

run "no_permissions" {
  command = plan

  assert {
    condition     = length(local.permission_arns) == 0
    error_message = "ARN handling must preserve the configured identifier and input contract."
  }
}

run "permission_name" {
  command = plan

  variables {
    permissions = ["AWSRAMDefaultPermissionSubnet"]
  }

  assert {
    condition     = local.permission_arns == ["arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet"]
    error_message = "ARN handling must preserve the configured identifier and input contract."
  }
}

run "commercial_permission" {
  command = plan

  variables {
    permissions = ["arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet"]
  }

  assert {
    condition     = tolist(local.permission_arns) == var.permissions
    error_message = "ARN handling must preserve the configured identifier and input contract."
  }
}

run "govcloud_permission" {
  command = plan

  variables {
    permissions = ["arn:aws-us-gov:ram::aws:permission/AWSRAMDefaultPermissionSubnet"]
  }

  assert {
    condition     = tolist(local.permission_arns) == var.permissions
    error_message = "ARN handling must preserve the configured identifier and input contract."
  }
}

run "china_permission" {
  command = plan

  variables {
    permissions = ["arn:aws-cn:ram::aws:permission/AWSRAMDefaultPermissionSubnet"]
  }

  assert {
    condition     = tolist(local.permission_arns) == var.permissions
    error_message = "ARN handling must preserve the configured identifier and input contract."
  }
}

run "customer_permission" {
  command = plan

  variables {
    permissions = ["arn:aws:ram:us-east-1:123456789012:permission/example"]
  }

  assert {
    condition     = tolist(local.permission_arns) == var.permissions
    error_message = "ARN handling must preserve the configured identifier and input contract."
  }
}

run "mixed_names_and_arns" {
  command = plan

  variables {
    permissions = [
      "AWSRAMDefaultPermissionSubnet",
      "arn:aws-cn:ram::aws:permission/AWSRAMDefaultPermissionSubnet",
      "AWSRAMDefaultPermissionSubnet",
      "arn:aws:ram:us-east-1:123456789012:permission/example",
    ]
  }

  assert {
    condition = local.permission_arns == [
      "arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet",
      "arn:aws-cn:ram::aws:permission/AWSRAMDefaultPermissionSubnet",
      "arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet",
      "arn:aws:ram:us-east-1:123456789012:permission/example",
    ]
    error_message = "Mixed names and ARNs must preserve their order and duplicate entries during normalization."
  }
}
