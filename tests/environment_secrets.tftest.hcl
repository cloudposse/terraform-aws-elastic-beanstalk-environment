mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/test" }
  }
  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111111111111:instance-profile/test" }
  }
  mock_resource "aws_security_group" {
    defaults = { arn = "arn:aws:ec2:us-east-2:111111111111:security-group/sg-12345678", id = "sg-12345678" }
  }
  mock_resource "aws_elastic_beanstalk_environment" {
    defaults = { load_balancers = ["arn:aws:elasticloadbalancing:us-east-2:111111111111:loadbalancer/app/awseb-test/abc"] }
  }
}

mock_provider "random" {}

variables {
  enabled                            = true
  namespace                          = "eg"
  name                               = "test"
  region                             = "us-east-2"
  elastic_beanstalk_application_name = "app"
  vpc_id                             = "vpc-12345678"
  application_subnets                = ["subnet-12345678"]
  solution_stack_name                = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
  loadbalancer_type                  = "application"
  enable_loadbalancer_logs           = false
}

run "default_empty_env_secrets" {
  command = plan

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:application:environmentsecrets"
    ]) == 0
    error_message = "No environmentsecrets settings should be emitted when env_secrets is empty"
  }

  assert {
    condition = !contains(
      [for st in data.aws_iam_policy_document.default[0].statement : st.sid],
      "AllowEnvSecretsAccess"
    )
    error_message = "AllowEnvSecretsAccess IAM statement should not be added when env_secrets is empty"
  }

  assert {
    condition = !contains(
      [for st in data.aws_iam_policy_document.default[0].statement : st.sid],
      "AllowEnvSecretsKmsDecrypt"
    )
    error_message = "AllowEnvSecretsKmsDecrypt IAM statement should not be added when env_secrets is empty"
  }
}

run "secrets_manager_with_json_key_extraction" {
  command = plan

  variables {
    env_secrets = {
      DB_USERNAME = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/app/db-AbCd12:username"
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/app/db-AbCd12:password"
      RAW_TOKEN   = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/app/token-XyZw98"
    }
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:application:environmentsecrets"
    ]) == 3
    error_message = "Expected 3 environmentsecrets settings"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:application:environmentsecrets" && s.name == "DB_USERNAME"
    ]) == "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/app/db-AbCd12:username"
    error_message = "DB_USERNAME setting should preserve the :json-key suffix"
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.actions
      if st.sid == "AllowEnvSecretsAccess"
    ])) == toset(["secretsmanager:GetSecretValue"])
    error_message = "IAM policy should grant only secretsmanager:GetSecretValue when only Secrets Manager ARNs are configured"
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.resources
      if st.sid == "AllowEnvSecretsAccess"
      ])) == toset([
      "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/app/db-AbCd12",
      "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/app/token-XyZw98",
    ])
    error_message = "IAM policy resources should strip :json-key suffixes and deduplicate base secret ARNs"
  }
}

run "ssm_parameter_store_only" {
  command = plan

  variables {
    env_secrets = {
      API_KEY = "arn:aws:ssm:us-east-2:111122223333:parameter/prod/app/api-key"
    }
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:application:environmentsecrets" && s.name == "API_KEY"
    ]) == "arn:aws:ssm:us-east-2:111122223333:parameter/prod/app/api-key"
    error_message = "API_KEY setting should reference the SSM parameter ARN"
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.actions
      if st.sid == "AllowEnvSecretsAccess"
    ])) == toset(["ssm:GetParameter"])
    error_message = "IAM policy should grant only ssm:GetParameter when only SSM parameter ARNs are configured"
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.resources
      if st.sid == "AllowEnvSecretsAccess"
    ])) == toset(["arn:aws:ssm:us-east-2:111122223333:parameter/prod/app/api-key"])
    error_message = "IAM policy resources should match the SSM parameter ARN"
  }
}

run "combined_secrets_ssm_and_kms" {
  command = plan

  variables {
    env_secrets = {
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/db-AbCd12:password"
      API_KEY     = "arn:aws:ssm:us-east-2:111122223333:parameter/prod/api-key"
    }
    env_secrets_kms_key_arns = [
      "arn:aws:kms:us-east-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab",
      "arn:aws:kms:us-east-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab",
    ]
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.actions
      if st.sid == "AllowEnvSecretsAccess"
    ])) == toset(["secretsmanager:GetSecretValue", "ssm:GetParameter"])
    error_message = "IAM policy should grant both secretsmanager:GetSecretValue and ssm:GetParameter"
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.actions
      if st.sid == "AllowEnvSecretsKmsDecrypt"
    ])) == toset(["kms:Decrypt"])
    error_message = "IAM policy should grant kms:Decrypt when env_secrets_kms_key_arns is provided"
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.resources
      if st.sid == "AllowEnvSecretsKmsDecrypt"
    ])) == toset(["arn:aws:kms:us-east-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"])
    error_message = "IAM policy should deduplicate KMS key ARNs"
  }
}

run "non_standard_partitions" {
  command = plan

  variables {
    env_secrets = {
      GOV_SECRET = "arn:aws-us-gov:secretsmanager:us-gov-west-1:111122223333:secret:app-AbCd12:token"
      CN_PARAM   = "arn:aws-cn:ssm:cn-north-1:111122223333:parameter/app/key"
    }
    env_secrets_kms_key_arns = [
      "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab",
    ]
  }

  assert {
    condition = toset(one([
      for st in data.aws_iam_policy_document.default[0].statement : st.resources
      if st.sid == "AllowEnvSecretsAccess"
      ])) == toset([
      "arn:aws-us-gov:secretsmanager:us-gov-west-1:111122223333:secret:app-AbCd12",
      "arn:aws-cn:ssm:cn-north-1:111122223333:parameter/app/key",
    ])
    error_message = "GovCloud and China partition ARNs should be supported"
  }
}

run "kms_key_arns_ignored_when_env_secrets_empty" {
  command = plan

  variables {
    env_secrets = {}
    env_secrets_kms_key_arns = [
      "arn:aws:kms:us-east-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab",
    ]
  }

  assert {
    condition = !contains(
      [for st in data.aws_iam_policy_document.default[0].statement : st.sid],
      "AllowEnvSecretsKmsDecrypt"
    )
    error_message = "AllowEnvSecretsKmsDecrypt IAM statement should not be added when env_secrets is empty"
  }
}

run "unknown_secret_arn_plans_cleanly" {
  command = plan

  module {
    source = "./tests/fixtures/unknown_env_secrets"
  }
}

run "disabled_module_with_env_secrets" {
  command = plan

  variables {
    enabled = false
    env_secrets = {
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/db-AbCd12"
    }
    env_secrets_kms_key_arns = [
      "arn:aws:kms:us-east-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab",
    ]
  }
}

run "reject_plaintext_secret" {
  command = plan

  variables {
    env_secrets = {
      DB_PASSWORD = "super-secret-plaintext"
    }
  }

  expect_failures = [var.env_secrets]
}

run "reject_non_secret_arn" {
  command = plan

  variables {
    env_secrets = {
      BUCKET = "arn:aws:s3:::my-bucket"
    }
  }

  expect_failures = [var.env_secrets]
}

run "reject_trailing_colon_secret_arn" {
  command = plan

  variables {
    env_secrets = {
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/db-AbCd12:"
    }
  }

  expect_failures = [var.env_secrets]
}

run "reject_double_colon_secret_arn" {
  command = plan

  variables {
    env_secrets = {
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/db-AbCd12::"
    }
  }

  expect_failures = [var.env_secrets]
}

run "reject_triple_colon_secret_arn" {
  command = plan

  variables {
    env_secrets = {
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/db-AbCd12:::"
    }
  }

  expect_failures = [var.env_secrets]
}

run "reject_whitespace_only_json_key" {
  command = plan

  variables {
    env_secrets = {
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/db-AbCd12:   "
    }
  }

  expect_failures = [var.env_secrets]
}

run "reject_ssm_json_key_suffix" {
  command = plan

  variables {
    env_secrets = {
      API_KEY = "arn:aws:ssm:us-east-2:111122223333:parameter/prod/api-key:jsonKey"
    }
  }

  expect_failures = [var.env_secrets]
}

run "reject_kms_alias_arn" {
  command = plan

  variables {
    env_secrets = {
      DB_PASSWORD = "arn:aws:secretsmanager:us-east-2:111122223333:secret:prod/db-AbCd12"
    }
    env_secrets_kms_key_arns = [
      "arn:aws:kms:us-east-2:111122223333:alias/my-key",
    ]
  }

  expect_failures = [var.env_secrets_kms_key_arns]
}
