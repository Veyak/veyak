// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'veyak_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$RequestItem {
  Object get field0;

  @override
  bool operator ==(Object other) {
    final _this = this as RequestItem;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RequestItem &&
            const DeepCollectionEquality().equals(other.field0, _this.field0));
  }

  @override
  int get hashCode {
    final _this = this as RequestItem;
    return Object.hash(
        runtimeType, const DeepCollectionEquality().hash(_this.field0));
  }

  @override
  String toString() {
    final _this = this as RequestItem;
    return 'RequestItem(field0: ${_this.field0})';
  }
}

/// @nodoc
class $RequestItemCopyWith<$Res> {
  $RequestItemCopyWith(RequestItem _, $Res Function(RequestItem) __);
}

/// Adds pattern-matching-related methods to [RequestItem].
extension RequestItemPatterns on RequestItem {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>({
    TResult Function(RequestItem_Http value)? http,
    TResult Function(RequestItem_Grpc value)? grpc,
    TResult Function(RequestItem_GraphQL value)? graphQl,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case RequestItem_Http() when http != null:
        return http(_that);
      case RequestItem_Grpc() when grpc != null:
        return grpc(_that);
      case RequestItem_GraphQL() when graphQl != null:
        return graphQl(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(RequestItem_Http value) http,
    required TResult Function(RequestItem_Grpc value) grpc,
    required TResult Function(RequestItem_GraphQL value) graphQl,
  }) {
    final _that = this;
    switch (_that) {
      case RequestItem_Http():
        return http(_that);
      case RequestItem_Grpc():
        return grpc(_that);
      case RequestItem_GraphQL():
        return graphQl(_that);
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(RequestItem_Http value)? http,
    TResult? Function(RequestItem_Grpc value)? grpc,
    TResult? Function(RequestItem_GraphQL value)? graphQl,
  }) {
    final _that = this;
    switch (_that) {
      case RequestItem_Http() when http != null:
        return http(_that);
      case RequestItem_Grpc() when grpc != null:
        return grpc(_that);
      case RequestItem_GraphQL() when graphQl != null:
        return graphQl(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>({
    TResult Function(ApiRequest field0)? http,
    TResult Function(GrpcRequest field0)? grpc,
    TResult Function(GraphQlRequest field0)? graphQl,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case RequestItem_Http() when http != null:
        return http(_that.field0);
      case RequestItem_Grpc() when grpc != null:
        return grpc(_that.field0);
      case RequestItem_GraphQL() when graphQl != null:
        return graphQl(_that.field0);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>({
    required TResult Function(ApiRequest field0) http,
    required TResult Function(GrpcRequest field0) grpc,
    required TResult Function(GraphQlRequest field0) graphQl,
  }) {
    final _that = this;
    switch (_that) {
      case RequestItem_Http():
        return http(_that.field0);
      case RequestItem_Grpc():
        return grpc(_that.field0);
      case RequestItem_GraphQL():
        return graphQl(_that.field0);
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>({
    TResult? Function(ApiRequest field0)? http,
    TResult? Function(GrpcRequest field0)? grpc,
    TResult? Function(GraphQlRequest field0)? graphQl,
  }) {
    final _that = this;
    switch (_that) {
      case RequestItem_Http() when http != null:
        return http(_that.field0);
      case RequestItem_Grpc() when grpc != null:
        return grpc(_that.field0);
      case RequestItem_GraphQL() when graphQl != null:
        return graphQl(_that.field0);
      case _:
        return null;
    }
  }
}

/// @nodoc

class RequestItem_Http extends RequestItem {
  const RequestItem_Http(this.field0) : super._();

  @override
  final ApiRequest field0;

  /// Create a copy of RequestItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RequestItem_HttpCopyWith<RequestItem_Http> get copyWith =>
      _$RequestItem_HttpCopyWithImpl<RequestItem_Http>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RequestItem_Http &&
            (identical(other.field0, field0) || other.field0 == field0));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, field0);
  }

  @override
  String toString() {
    return 'RequestItem.http(field0: $field0)';
  }
}

/// @nodoc
abstract mixin class $RequestItem_HttpCopyWith<$Res>
    implements $RequestItemCopyWith<$Res> {
  factory $RequestItem_HttpCopyWith(
          RequestItem_Http value, $Res Function(RequestItem_Http) _then) =
      _$RequestItem_HttpCopyWithImpl;
  @useResult
  $Res call({ApiRequest field0});
}

/// @nodoc
class _$RequestItem_HttpCopyWithImpl<$Res>
    implements $RequestItem_HttpCopyWith<$Res> {
  _$RequestItem_HttpCopyWithImpl(this._self, this._then);

  final RequestItem_Http _self;
  final $Res Function(RequestItem_Http) _then;

  /// Create a copy of RequestItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? field0 = null,
  }) {
    return _then(RequestItem_Http(
      null == field0
          ? _self.field0
          : field0 // ignore: cast_nullable_to_non_nullable
              as ApiRequest,
    ));
  }
}

/// @nodoc

class RequestItem_Grpc extends RequestItem {
  const RequestItem_Grpc(this.field0) : super._();

  @override
  final GrpcRequest field0;

  /// Create a copy of RequestItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RequestItem_GrpcCopyWith<RequestItem_Grpc> get copyWith =>
      _$RequestItem_GrpcCopyWithImpl<RequestItem_Grpc>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RequestItem_Grpc &&
            (identical(other.field0, field0) || other.field0 == field0));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, field0);
  }

  @override
  String toString() {
    return 'RequestItem.grpc(field0: $field0)';
  }
}

/// @nodoc
abstract mixin class $RequestItem_GrpcCopyWith<$Res>
    implements $RequestItemCopyWith<$Res> {
  factory $RequestItem_GrpcCopyWith(
          RequestItem_Grpc value, $Res Function(RequestItem_Grpc) _then) =
      _$RequestItem_GrpcCopyWithImpl;
  @useResult
  $Res call({GrpcRequest field0});
}

/// @nodoc
class _$RequestItem_GrpcCopyWithImpl<$Res>
    implements $RequestItem_GrpcCopyWith<$Res> {
  _$RequestItem_GrpcCopyWithImpl(this._self, this._then);

  final RequestItem_Grpc _self;
  final $Res Function(RequestItem_Grpc) _then;

  /// Create a copy of RequestItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? field0 = null,
  }) {
    return _then(RequestItem_Grpc(
      null == field0
          ? _self.field0
          : field0 // ignore: cast_nullable_to_non_nullable
              as GrpcRequest,
    ));
  }
}

/// @nodoc

class RequestItem_GraphQL extends RequestItem {
  const RequestItem_GraphQL(this.field0) : super._();

  @override
  final GraphQlRequest field0;

  /// Create a copy of RequestItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RequestItem_GraphQLCopyWith<RequestItem_GraphQL> get copyWith =>
      _$RequestItem_GraphQLCopyWithImpl<RequestItem_GraphQL>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RequestItem_GraphQL &&
            (identical(other.field0, field0) || other.field0 == field0));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, field0);
  }

  @override
  String toString() {
    return 'RequestItem.graphQl(field0: $field0)';
  }
}

/// @nodoc
abstract mixin class $RequestItem_GraphQLCopyWith<$Res>
    implements $RequestItemCopyWith<$Res> {
  factory $RequestItem_GraphQLCopyWith(
          RequestItem_GraphQL value, $Res Function(RequestItem_GraphQL) _then) =
      _$RequestItem_GraphQLCopyWithImpl;
  @useResult
  $Res call({GraphQlRequest field0});
}

/// @nodoc
class _$RequestItem_GraphQLCopyWithImpl<$Res>
    implements $RequestItem_GraphQLCopyWith<$Res> {
  _$RequestItem_GraphQLCopyWithImpl(this._self, this._then);

  final RequestItem_GraphQL _self;
  final $Res Function(RequestItem_GraphQL) _then;

  /// Create a copy of RequestItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? field0 = null,
  }) {
    return _then(RequestItem_GraphQL(
      null == field0
          ? _self.field0
          : field0 // ignore: cast_nullable_to_non_nullable
              as GraphQlRequest,
    ));
  }
}

/// @nodoc
mixin _$StepAction {
  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is StepAction);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'StepAction()';
  }
}

/// @nodoc
class $StepActionCopyWith<$Res> {
  $StepActionCopyWith(StepAction _, $Res Function(StepAction) __);
}

/// Adds pattern-matching-related methods to [StepAction].
extension StepActionPatterns on StepAction {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>({
    TResult Function(StepAction_Continue value)? continue_,
    TResult Function(StepAction_Goto value)? goto,
    TResult Function(StepAction_Stop value)? stop,
    TResult Function(StepAction_Fail value)? fail,
    TResult Function(StepAction_Retry value)? retry,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case StepAction_Continue() when continue_ != null:
        return continue_(_that);
      case StepAction_Goto() when goto != null:
        return goto(_that);
      case StepAction_Stop() when stop != null:
        return stop(_that);
      case StepAction_Fail() when fail != null:
        return fail(_that);
      case StepAction_Retry() when retry != null:
        return retry(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(StepAction_Continue value) continue_,
    required TResult Function(StepAction_Goto value) goto,
    required TResult Function(StepAction_Stop value) stop,
    required TResult Function(StepAction_Fail value) fail,
    required TResult Function(StepAction_Retry value) retry,
  }) {
    final _that = this;
    switch (_that) {
      case StepAction_Continue():
        return continue_(_that);
      case StepAction_Goto():
        return goto(_that);
      case StepAction_Stop():
        return stop(_that);
      case StepAction_Fail():
        return fail(_that);
      case StepAction_Retry():
        return retry(_that);
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(StepAction_Continue value)? continue_,
    TResult? Function(StepAction_Goto value)? goto,
    TResult? Function(StepAction_Stop value)? stop,
    TResult? Function(StepAction_Fail value)? fail,
    TResult? Function(StepAction_Retry value)? retry,
  }) {
    final _that = this;
    switch (_that) {
      case StepAction_Continue() when continue_ != null:
        return continue_(_that);
      case StepAction_Goto() when goto != null:
        return goto(_that);
      case StepAction_Stop() when stop != null:
        return stop(_that);
      case StepAction_Fail() when fail != null:
        return fail(_that);
      case StepAction_Retry() when retry != null:
        return retry(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>({
    TResult Function()? continue_,
    TResult Function(String stepId)? goto,
    TResult Function()? stop,
    TResult Function()? fail,
    TResult Function(int maxAttempts, BigInt delayMs, RetryBackoff? backoff)?
        retry,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case StepAction_Continue() when continue_ != null:
        return continue_();
      case StepAction_Goto() when goto != null:
        return goto(_that.stepId);
      case StepAction_Stop() when stop != null:
        return stop();
      case StepAction_Fail() when fail != null:
        return fail();
      case StepAction_Retry() when retry != null:
        return retry(_that.maxAttempts, _that.delayMs, _that.backoff);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>({
    required TResult Function() continue_,
    required TResult Function(String stepId) goto,
    required TResult Function() stop,
    required TResult Function() fail,
    required TResult Function(
            int maxAttempts, BigInt delayMs, RetryBackoff? backoff)
        retry,
  }) {
    final _that = this;
    switch (_that) {
      case StepAction_Continue():
        return continue_();
      case StepAction_Goto():
        return goto(_that.stepId);
      case StepAction_Stop():
        return stop();
      case StepAction_Fail():
        return fail();
      case StepAction_Retry():
        return retry(_that.maxAttempts, _that.delayMs, _that.backoff);
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>({
    TResult? Function()? continue_,
    TResult? Function(String stepId)? goto,
    TResult? Function()? stop,
    TResult? Function()? fail,
    TResult? Function(int maxAttempts, BigInt delayMs, RetryBackoff? backoff)?
        retry,
  }) {
    final _that = this;
    switch (_that) {
      case StepAction_Continue() when continue_ != null:
        return continue_();
      case StepAction_Goto() when goto != null:
        return goto(_that.stepId);
      case StepAction_Stop() when stop != null:
        return stop();
      case StepAction_Fail() when fail != null:
        return fail();
      case StepAction_Retry() when retry != null:
        return retry(_that.maxAttempts, _that.delayMs, _that.backoff);
      case _:
        return null;
    }
  }
}

/// @nodoc

class StepAction_Continue extends StepAction {
  const StepAction_Continue() : super._();

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is StepAction_Continue);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'StepAction.continue_()';
  }
}

/// @nodoc

class StepAction_Goto extends StepAction {
  const StepAction_Goto({required this.stepId}) : super._();

  final String stepId;

  /// Create a copy of StepAction
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $StepAction_GotoCopyWith<StepAction_Goto> get copyWith =>
      _$StepAction_GotoCopyWithImpl<StepAction_Goto>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is StepAction_Goto &&
            (identical(other.stepId, stepId) || other.stepId == stepId));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, stepId);
  }

  @override
  String toString() {
    return 'StepAction.goto(stepId: $stepId)';
  }
}

/// @nodoc
abstract mixin class $StepAction_GotoCopyWith<$Res>
    implements $StepActionCopyWith<$Res> {
  factory $StepAction_GotoCopyWith(
          StepAction_Goto value, $Res Function(StepAction_Goto) _then) =
      _$StepAction_GotoCopyWithImpl;
  @useResult
  $Res call({String stepId});
}

/// @nodoc
class _$StepAction_GotoCopyWithImpl<$Res>
    implements $StepAction_GotoCopyWith<$Res> {
  _$StepAction_GotoCopyWithImpl(this._self, this._then);

  final StepAction_Goto _self;
  final $Res Function(StepAction_Goto) _then;

  /// Create a copy of StepAction
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? stepId = null,
  }) {
    return _then(StepAction_Goto(
      stepId: null == stepId
          ? _self.stepId
          : stepId // ignore: cast_nullable_to_non_nullable
              as String,
    ));
  }
}

/// @nodoc

class StepAction_Stop extends StepAction {
  const StepAction_Stop() : super._();

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is StepAction_Stop);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'StepAction.stop()';
  }
}

/// @nodoc

class StepAction_Fail extends StepAction {
  const StepAction_Fail() : super._();

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is StepAction_Fail);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'StepAction.fail()';
  }
}

/// @nodoc

class StepAction_Retry extends StepAction {
  const StepAction_Retry(
      {required this.maxAttempts, required this.delayMs, this.backoff})
      : super._();

  final int maxAttempts;
  final BigInt delayMs;
  final RetryBackoff? backoff;

  /// Create a copy of StepAction
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $StepAction_RetryCopyWith<StepAction_Retry> get copyWith =>
      _$StepAction_RetryCopyWithImpl<StepAction_Retry>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is StepAction_Retry &&
            (identical(other.maxAttempts, maxAttempts) ||
                other.maxAttempts == maxAttempts) &&
            (identical(other.delayMs, delayMs) || other.delayMs == delayMs) &&
            (identical(other.backoff, backoff) || other.backoff == backoff));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, maxAttempts, delayMs, backoff);
  }

  @override
  String toString() {
    return 'StepAction.retry(maxAttempts: $maxAttempts, delayMs: $delayMs, backoff: $backoff)';
  }
}

/// @nodoc
abstract mixin class $StepAction_RetryCopyWith<$Res>
    implements $StepActionCopyWith<$Res> {
  factory $StepAction_RetryCopyWith(
          StepAction_Retry value, $Res Function(StepAction_Retry) _then) =
      _$StepAction_RetryCopyWithImpl;
  @useResult
  $Res call({int maxAttempts, BigInt delayMs, RetryBackoff? backoff});
}

/// @nodoc
class _$StepAction_RetryCopyWithImpl<$Res>
    implements $StepAction_RetryCopyWith<$Res> {
  _$StepAction_RetryCopyWithImpl(this._self, this._then);

  final StepAction_Retry _self;
  final $Res Function(StepAction_Retry) _then;

  /// Create a copy of StepAction
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? maxAttempts = null,
    Object? delayMs = null,
    Object? backoff = freezed,
  }) {
    return _then(StepAction_Retry(
      maxAttempts: null == maxAttempts
          ? _self.maxAttempts
          : maxAttempts // ignore: cast_nullable_to_non_nullable
              as int,
      delayMs: null == delayMs
          ? _self.delayMs
          : delayMs // ignore: cast_nullable_to_non_nullable
              as BigInt,
      backoff: freezed == backoff
          ? _self.backoff
          : backoff // ignore: cast_nullable_to_non_nullable
              as RetryBackoff?,
    ));
  }
}

// dart format on
