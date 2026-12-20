removed {
  from = module.function_app.azurerm_function_app_flex_consumption.function

  lifecycle {
    destroy = false
  }
}

removed {
  from = module.function_app.azurerm_service_plan.function

  lifecycle {
    destroy = false
  }
}

removed {
  from = module.function_app

  lifecycle {
    destroy = false
  }
}
