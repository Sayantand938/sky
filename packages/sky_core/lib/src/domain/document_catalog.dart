abstract interface class DocumentCatalog {
  Future<List<String>> listPaths({int limit = 1000});
}
