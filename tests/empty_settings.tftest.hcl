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
  enable_loadbalancer_logs           = false
}

run "minimal_alb_emits_no_empty_settings" {
  command = apply

  variables {
    loadbalancer_type = "application"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.value == ""
    ]) == 0
    error_message = "No setting block should have an empty string value"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:ec2:instances" && s.name == "SpotMaxPrice"
    ]) == 0
    error_message = "SpotMaxPrice should not be emitted when spot_max_price is -1"
  }
}

run "minimal_classic_and_single_instance_emit_no_empty_settings" {
  command = apply

  variables {
    environment_type  = "SingleInstance"
    loadbalancer_type = "classic"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.value == ""
    ]) == 0
    error_message = "No setting block should have an empty string value for classic/SingleInstance"
  }
}

run "spot_max_price_emitted_once_when_set" {
  command = plan

  variables {
    loadbalancer_type     = "application"
    enable_spot_instances = true
    spot_max_price        = 0.05
    keypair               = "my-key"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:ec2:instances" && s.name == "SpotMaxPrice"
    ]) == 1
    error_message = "SpotMaxPrice should be emitted exactly once when spot_max_price is set"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:autoscaling:launchconfiguration" && s.name == "EC2KeyName"
    ]) == "my-key"
    error_message = "EC2KeyName should be emitted when keypair is non-empty"
  }
}

run "no_security_groups_emits_no_empty_setting" {
  command = plan

  variables {
    loadbalancer_type             = "application"
    create_security_group         = false
    associated_security_group_ids = []
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:autoscaling:launchconfiguration" && s.name == "SecurityGroups"
    ]) == 0
    error_message = "Launch configuration SecurityGroups should not be emitted when empty"
  }
}

run "minimal_nlb_and_worker_emit_no_empty_settings" {
  command = apply

  variables {
    loadbalancer_type = "network"
    name              = null
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.value == ""
    ]) == 0
    error_message = "No setting block should have an empty string value for NLB or empty module name"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:application:environment" && s.name == "BASE_HOST"
    ]) == 0
    error_message = "BASE_HOST should not be emitted when module.this.name is empty"
  }
}

run "worker_tier_emits_no_empty_settings" {
  command = apply

  variables {
    tier = "Worker"
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.value == ""
    ]) == 0
    error_message = "No setting block should have an empty string value for Worker tier"
  }
}
