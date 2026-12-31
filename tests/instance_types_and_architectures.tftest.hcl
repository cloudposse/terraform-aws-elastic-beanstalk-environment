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

run "default_backwards_compatible" {
  command = plan

  variables {
    instance_type = "t3.micro"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:ec2:instances" && s.name == "InstanceTypes"
    ]) == "t3.micro"
    error_message = "Default InstanceTypes should fall back to var.instance_type"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:ec2:instances" && s.name == "SupportedArchitectures"
    ]) == 0
    error_message = "SupportedArchitectures should not be emitted when supported_architectures is empty"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:ec2:instances" && s.name == "SpotAllocationStrategy"
    ]) == 0
    error_message = "SpotAllocationStrategy should not be emitted when spot_allocation_strategy is null"
  }
}

run "graviton_multi_instance_spot_fleet" {
  command = plan

  variables {
    instance_type            = "t3.micro"
    instance_types           = ["t4g.medium", "t4g.small", "t4g.medium", "m7g.medium"]
    supported_architectures  = ["arm64", "arm64"]
    enable_spot_instances    = true
    spot_allocation_strategy = "capacity-optimized-prioritized"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:ec2:instances" && s.name == "InstanceTypes"
    ]) == "t4g.medium,t4g.small,m7g.medium"
    error_message = "instance_types should take precedence over instance_type, deduplicate, and preserve caller order"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:ec2:instances" && s.name == "SupportedArchitectures"
    ]) == "arm64"
    error_message = "supported_architectures should deduplicate and emit SupportedArchitectures"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:ec2:instances" && s.name == "SpotAllocationStrategy"
    ]) == "capacity-optimized-prioritized"
    error_message = "spot_allocation_strategy should emit SpotAllocationStrategy"
  }
}

run "reject_invalid_instance_type" {
  command = plan

  variables {
    instance_types = ["t4g.small", "invalid_instance"]
  }

  expect_failures = [var.instance_types]
}

run "reject_degenerate_instance_type" {
  command = plan

  variables {
    instance_types = ["123.456"]
  }

  expect_failures = [var.instance_types]
}

run "reject_too_many_instance_types" {
  command = plan

  variables {
    instance_types = [for i in range(41) : "t4g.small"]
  }

  expect_failures = [var.instance_types]
}

run "reject_invalid_architecture" {
  command = plan

  variables {
    supported_architectures = ["riscv64"]
  }

  expect_failures = [var.supported_architectures]
}

run "reject_invalid_spot_allocation_strategy" {
  command = plan

  variables {
    spot_allocation_strategy = "cheapest"
  }

  expect_failures = [var.spot_allocation_strategy]
}
