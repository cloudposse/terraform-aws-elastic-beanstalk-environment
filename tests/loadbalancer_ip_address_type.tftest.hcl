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

run "default_omits_ip_address_type" {
  command = plan

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elbv2:loadbalancer" && s.name == "IpAddressType"
    ]) == 0
    error_message = "IpAddressType should not be emitted when loadbalancer_ip_address_type is null"
  }
}

run "alb_dualstack" {
  command = plan

  variables {
    loadbalancer_type            = "application"
    loadbalancer_ip_address_type = "dualstack"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elbv2:loadbalancer" && s.name == "IpAddressType"
    ]) == "dualstack"
    error_message = "Dedicated ALB should emit IpAddressType = dualstack"
  }
}

run "nlb_dualstack" {
  command = plan

  variables {
    loadbalancer_type            = "network"
    loadbalancer_ip_address_type = "dualstack"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elbv2:loadbalancer" && s.name == "IpAddressType"
    ]) == "dualstack"
    error_message = "NLB should emit IpAddressType = dualstack"
  }
}

run "alb_explicit_ipv4" {
  command = plan

  variables {
    loadbalancer_type            = "application"
    loadbalancer_ip_address_type = "ipv4"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elbv2:loadbalancer" && s.name == "IpAddressType"
    ]) == "ipv4"
    error_message = "Dedicated ALB should emit IpAddressType = ipv4 when explicitly configured"
  }
}

run "reject_invalid_ip_address_type" {
  command = plan

  variables {
    loadbalancer_ip_address_type = "ipv6"
  }

  expect_failures = [var.loadbalancer_ip_address_type]
}

run "reject_classic_load_balancer" {
  command = plan

  variables {
    loadbalancer_type            = "classic"
    loadbalancer_ip_address_type = "dualstack"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_shared_alb" {
  command = plan

  variables {
    loadbalancer_type            = "application"
    loadbalancer_is_shared       = true
    shared_loadbalancer_arn      = "arn:aws:elasticloadbalancing:us-east-2:111111111111:loadbalancer/app/shared/abc"
    loadbalancer_ip_address_type = "dualstack"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_single_instance" {
  command = plan

  variables {
    environment_type             = "SingleInstance"
    loadbalancer_type            = "application"
    loadbalancer_ip_address_type = "dualstack"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_worker_tier" {
  command = plan

  variables {
    tier                         = "Worker"
    loadbalancer_ip_address_type = "dualstack"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}
