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

run "default_omits_disable_imdsv1" {
  command = plan

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:autoscaling:launchconfiguration" && s.name == "DisableIMDSv1"
    ]) == 0
    error_message = "DisableIMDSv1 should not be emitted when disable_imdsv1 is null"
  }
}

run "disable_imdsv1_true" {
  command = plan

  variables {
    disable_imdsv1 = true
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:autoscaling:launchconfiguration" && s.name == "DisableIMDSv1"
    ]) == "true"
    error_message = "DisableIMDSv1 should be set to \"true\" when disable_imdsv1 is true"
  }
}

run "disable_imdsv1_false" {
  command = plan

  variables {
    disable_imdsv1 = false
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:autoscaling:launchconfiguration" && s.name == "DisableIMDSv1"
    ]) == "false"
    error_message = "DisableIMDSv1 should be set to \"false\" when disable_imdsv1 is false"
  }
}
