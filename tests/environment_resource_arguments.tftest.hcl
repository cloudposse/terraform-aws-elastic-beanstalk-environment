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
  loadbalancer_type                  = "application"
  enable_loadbalancer_logs           = false
}

run "solution_stack_with_cname_prefix" {
  command = plan

  variables {
    solution_stack_name = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
    cname_prefix        = "my-app-prod"
  }

  assert {
    condition     = aws_elastic_beanstalk_environment.default[0].solution_stack_name == "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
    error_message = "solution_stack_name should be set"
  }

  assert {
    condition     = aws_elastic_beanstalk_environment.default[0].cname_prefix == "my-app-prod"
    error_message = "cname_prefix should be set"
  }
}

run "custom_platform_arn_without_solution_stack" {
  command = plan

  variables {
    platform_arn = "arn:aws:elasticbeanstalk:us-east-2:111122223333:platform/my-custom-platform/1.0.0"
  }

  assert {
    condition     = aws_elastic_beanstalk_environment.default[0].platform_arn == "arn:aws:elasticbeanstalk:us-east-2:111122223333:platform/my-custom-platform/1.0.0"
    error_message = "platform_arn should be set"
  }
}

run "managed_platform_arn" {
  command = plan

  variables {
    platform_arn = "arn:aws:elasticbeanstalk:::platform/Node.js 24 running on 64bit Amazon Linux 2023"
  }

  assert {
    condition     = aws_elastic_beanstalk_environment.default[0].platform_arn == "arn:aws:elasticbeanstalk:::platform/Node.js 24 running on 64bit Amazon Linux 2023"
    error_message = "managed platform_arn should be accepted"
  }
}

run "template_name_without_solution_stack" {
  command = plan

  variables {
    template_name = "my-saved-template"
  }

  assert {
    condition     = aws_elastic_beanstalk_environment.default[0].template_name == "my-saved-template"
    error_message = "template_name should be set"
  }
}

run "empty_solution_stack_with_platform_arn" {
  command = plan

  variables {
    solution_stack_name = ""
    platform_arn        = "arn:aws:elasticbeanstalk:us-east-2:111122223333:platform/my-custom-platform/1.0.0"
  }

  assert {
    condition     = aws_elastic_beanstalk_environment.default[0].platform_arn == "arn:aws:elasticbeanstalk:us-east-2:111122223333:platform/my-custom-platform/1.0.0"
    error_message = "platform_arn should be set when solution_stack_name is empty string"
  }
}

run "disabled_module_requires_no_platform_source" {
  command = plan

  variables {
    enabled = false
  }
}

run "reject_none_specified" {
  command = plan

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_solution_stack_and_platform_arn" {
  command = plan

  variables {
    solution_stack_name = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
    platform_arn        = "arn:aws:elasticbeanstalk:us-east-2:111122223333:platform/my-custom-platform/1.0.0"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_platform_arn_and_template_name" {
  command = plan

  variables {
    platform_arn  = "arn:aws:elasticbeanstalk:us-east-2:111122223333:platform/my-custom-platform/1.0.0"
    template_name = "my-saved-template"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}

run "reject_invalid_platform_arn" {
  command = plan

  variables {
    platform_arn = "not-a-platform-arn"
  }

  expect_failures = [var.platform_arn]
}

run "reject_platform_arn_invalid_account_id" {
  command = plan

  variables {
    platform_arn = "arn:aws:elasticbeanstalk:us-east-2:123:platform/my-custom-platform/1.0.0"
  }

  expect_failures = [var.platform_arn]
}

run "reject_blank_template_name" {
  command = plan

  variables {
    template_name = "   "
  }

  expect_failures = [var.template_name]
}

run "reject_invalid_cname_prefix_too_short" {
  command = plan

  variables {
    solution_stack_name = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
    cname_prefix        = "abc"
  }

  expect_failures = [var.cname_prefix]
}

run "reject_invalid_cname_prefix_leading_hyphen" {
  command = plan

  variables {
    solution_stack_name = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
    cname_prefix        = "-my-app"
  }

  expect_failures = [var.cname_prefix]
}

run "reject_invalid_cname_prefix_uppercase" {
  command = plan

  variables {
    solution_stack_name = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
    cname_prefix        = "My-App-Prod"
  }

  expect_failures = [var.cname_prefix]
}

run "reject_cname_prefix_on_worker_tier" {
  command = plan

  variables {
    tier                = "Worker"
    solution_stack_name = "64bit Amazon Linux 2023 v4.13.10 running Python 3.14"
    cname_prefix        = "my-worker-app"
  }

  expect_failures = [aws_elastic_beanstalk_environment.default]
}
