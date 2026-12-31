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

run "default_omits_traffic_splitting_settings" {
  command = plan

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:trafficsplitting"
    ]) == 0
    error_message = "No aws:elasticbeanstalk:trafficsplitting settings should be emitted by default"
  }
}

run "traffic_splitting_configured" {
  command = plan

  variables {
    deployment_policy                     = "TrafficSplitting"
    traffic_splitting_new_version_percent = 20
    traffic_splitting_evaluation_time     = 10
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:command" && s.name == "DeploymentPolicy"
    ]) == "TrafficSplitting"
    error_message = "DeploymentPolicy should be TrafficSplitting"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:trafficsplitting" && s.name == "NewVersionPercent"
    ]) == "20"
    error_message = "NewVersionPercent should be 20"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:trafficsplitting" && s.name == "EvaluationTime"
    ]) == "10"
    error_message = "EvaluationTime should be 10"
  }
}

run "reject_percent_out_of_range" {
  command = plan

  variables {
    traffic_splitting_new_version_percent = 0
  }

  expect_failures = [var.traffic_splitting_new_version_percent]
}

run "reject_percent_above_maximum" {
  command = plan

  variables {
    traffic_splitting_new_version_percent = 101
  }

  expect_failures = [var.traffic_splitting_new_version_percent]
}

run "reject_percent_non_integer" {
  command = plan

  variables {
    traffic_splitting_new_version_percent = 12.5
  }

  expect_failures = [var.traffic_splitting_new_version_percent]
}

run "reject_evaluation_time_below_minimum" {
  command = plan

  variables {
    traffic_splitting_evaluation_time = 2
  }

  expect_failures = [var.traffic_splitting_evaluation_time]
}

run "reject_evaluation_time_above_maximum" {
  command = plan

  variables {
    traffic_splitting_evaluation_time = 601
  }

  expect_failures = [var.traffic_splitting_evaluation_time]
}

run "reject_evaluation_time_non_integer" {
  command = plan

  variables {
    traffic_splitting_evaluation_time = 5.5
  }

  expect_failures = [var.traffic_splitting_evaluation_time]
}
