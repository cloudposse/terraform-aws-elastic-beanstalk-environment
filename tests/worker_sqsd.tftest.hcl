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
    defaults = { load_balancers = [] }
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

run "default_omits_sqsd_settings" {
  command = plan

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:sqsd"
    ]) == 0
    error_message = "No aws:elasticbeanstalk:sqsd settings should be emitted when worker_sqsd is null"
  }
}

run "worker_sqsd_full_config" {
  command = plan

  variables {
    tier = "Worker"
    worker_sqsd = {
      worker_queue_url         = "https://sqs.us-east-2.amazonaws.com/111122223333/my-worker-queue"
      http_path                = "/tasks"
      mime_type                = "application/json"
      http_connections         = 25
      connect_timeout          = 5
      inactivity_timeout       = 300
      visibility_timeout       = 360
      error_visibility_timeout = 10
      retention_period         = 345600
      max_retries              = 5
    }
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:sqsd"
    ]) == 10
    error_message = "All 10 aws:elasticbeanstalk:sqsd settings should be emitted when configured"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:sqsd" && s.name == "WorkerQueueURL"
    ]) == "https://sqs.us-east-2.amazonaws.com/111122223333/my-worker-queue"
    error_message = "WorkerQueueURL should match input"
  }

  assert {
    condition = one([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s.value
      if s.namespace == "aws:elasticbeanstalk:sqsd" && s.name == "MaxRetries"
    ]) == "5"
    error_message = "MaxRetries should be \"5\""
  }
}

run "worker_sqsd_partial_config" {
  command = plan

  variables {
    tier = "Worker"
    worker_sqsd = {
      http_path   = "/jobs"
      max_retries = 3
    }
  }

  assert {
    condition = length([
      for s in aws_elastic_beanstalk_environment.default[0].setting : s
      if s.namespace == "aws:elasticbeanstalk:sqsd"
    ]) == 2
    error_message = "Only the 2 configured sqsd settings should be emitted"
  }
}

run "reject_worker_sqsd_on_webserver_tier" {
  command = plan

  variables {
    tier = "WebServer"
    worker_sqsd = {
      http_path = "/tasks"
    }
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_invalid_queue_url" {
  command = plan

  variables {
    tier = "Worker"
    worker_sqsd = {
      worker_queue_url = "http://insecure.example.com/queue"
    }
  }

  expect_failures = [var.worker_sqsd]
}

run "reject_invalid_http_path" {
  command = plan

  variables {
    tier = "Worker"
    worker_sqsd = {
      http_path = "tasks"
    }
  }

  expect_failures = [var.worker_sqsd]
}

run "reject_out_of_range_max_retries" {
  command = plan

  variables {
    tier = "Worker"
    worker_sqsd = {
      max_retries = 101
    }
  }

  expect_failures = [var.worker_sqsd]
}
