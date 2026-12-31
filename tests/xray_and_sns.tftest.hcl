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

run "defaults_omit_xray_and_sns_settings" {
  command = plan

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if contains(["aws:elasticbeanstalk:xray", "aws:elasticbeanstalk:sns:topics"], s.namespace)
    ]) == 0
    error_message = "X-Ray and SNS notification settings should not be emitted by default"
  }
}

run "xray_and_sns_topic_arn_configured" {
  command = plan

  variables {
    xray_enabled           = true
    notification_endpoint  = "alerts@example.com"
    notification_protocol  = "email"
    notification_topic_arn = "arn:aws:sns:us-east-2:111122223333:eb-alerts"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:xray" && s.name == "XRayEnabled"
    ]) == "true"
    error_message = "XRayEnabled should be \"true\""
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:sns:topics" && s.name == "Notification Endpoint"
    ]) == "alerts@example.com"
    error_message = "Notification Endpoint should be alerts@example.com"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:sns:topics" && s.name == "Notification Protocol"
    ]) == "email"
    error_message = "Notification Protocol should be email"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:sns:topics" && s.name == "Notification Topic ARN"
    ]) == "arn:aws:sns:us-east-2:111122223333:eb-alerts"
    error_message = "Notification Topic ARN should match input"
  }
}

run "sns_topic_name_configured" {
  command = plan

  variables {
    notification_endpoint   = "alerts@example.com"
    notification_protocol   = "email"
    notification_topic_name = "eb-alerts"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:sns:topics" && s.name == "Notification Topic Name"
    ]) == "eb-alerts"
    error_message = "Notification Topic Name should match input"
  }
}

run "xray_explicitly_false" {
  command = plan

  variables {
    xray_enabled = false
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:xray" && s.name == "XRayEnabled"
    ]) == "false"
    error_message = "XRayEnabled should be \"false\" when explicitly disabled"
  }
}

run "reject_both_topic_arn_and_name" {
  command = plan

  variables {
    notification_topic_arn  = "arn:aws:sns:us-east-2:111122223333:eb-alerts"
    notification_topic_name = "eb-alerts"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_empty_notification_endpoint" {
  command = plan

  variables {
    notification_endpoint = "   "
  }

  expect_failures = [var.notification_endpoint]
}

run "reject_invalid_notification_protocol" {
  command = plan

  variables {
    notification_protocol = "sms"
  }

  expect_failures = [var.notification_protocol]
}

run "reject_invalid_notification_topic_arn" {
  command = plan

  variables {
    notification_topic_arn = "not-an-sns-arn"
  }

  expect_failures = [var.notification_topic_arn]
}

run "reject_empty_notification_topic_name" {
  command = plan

  variables {
    notification_topic_name = ""
  }

  expect_failures = [var.notification_topic_name]
}

run "reject_invalid_chars_notification_topic_name" {
  command = plan

  variables {
    notification_topic_name = "invalid topic!"
  }

  expect_failures = [var.notification_topic_name]
}
