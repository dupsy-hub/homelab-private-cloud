# Quick tests with a pretend Proxmox. The real one is tested in e2e.yml.
mock_provider "proxmox" {}

variables {
  ssh_public_key = "ssh-ed25519 AAAA test"
}

run "creates_both_servers" {
  command = plan

  assert {
    condition     = toset(keys(proxmox_virtual_environment_vm.server)) == toset(["identity", "apps"])
    error_message = "Expected the servers identity and apps."
  }
  assert {
    condition     = sum([for s in var.servers : s.memory]) <= 8192
    error_message = "Together the servers may use at most 8 GB: the test machine has no more to give."
  }
}

run "refuses_the_same_address_twice" {
  command = plan

  variables {
    servers = {
      one = { id = 110, address = "10.10.10.10", cores = 1, memory = 1024, disk = 10 }
      two = { id = 111, address = "10.10.10.10", cores = 1, memory = 1024, disk = 10 }
    }
  }
  expect_failures = [var.servers]
}

run "refuses_the_address_of_proxmox" {
  command = plan

  variables {
    servers = {
      one = { id = 110, address = "10.10.10.1", cores = 1, memory = 1024, disk = 10 }
    }
  }
  expect_failures = [var.servers]
}
