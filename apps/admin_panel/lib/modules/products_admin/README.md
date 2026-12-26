# products_admin

Lista de productos de la empresa.

- El administrador sube el Excel desde el panel (nunca se guarda en el
  repositorio, que es público). Se reconocen las columnas `ItemCode` e
  `ItemName` (obligatorias) y, para filtrar, código de barras, línea, marca,
  contratante y tipo.
- Subir otro Excel reemplaza la lista. Los productos ocultos siguen ocultos.
- Al celular solo llega código y nombre de los productos visibles
  (`catalog/products`). La lista completa está en `catalogAdmin/products`,
  que los vendedores no pueden leer.
- Los pedidos y formularios copian código y nombre: cambiar la lista no
  altera lo ya enviado.
