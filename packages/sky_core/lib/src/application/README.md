# application/

Use cases + the backend contract — pure Dart only.

- `contract.dart` declares every method the UI needs. UI layers
  depend on this interface, never on infrastructure.
- Errors cross the boundary as failure types (define an `ApiFailure`
  sealed class here with the first error case), never raw exceptions.
- Validation and facades over the contract live here too.
