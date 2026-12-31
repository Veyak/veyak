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

/// @nodoc
mixin _$WorkflowRunEvent {
  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is WorkflowRunEvent);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'WorkflowRunEvent()';
  }
}

/// @nodoc
class $WorkflowRunEventCopyWith<$Res> {
  $WorkflowRunEventCopyWith(
      WorkflowRunEvent _, $Res Function(WorkflowRunEvent) __);
}

/// Adds pattern-matching-related methods to [WorkflowRunEvent].
extension WorkflowRunEventPatterns on WorkflowRunEvent {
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
    TResult Function(WorkflowRunEvent_RunStarted value)? runStarted,
    TResult Function(WorkflowRunEvent_StepStarted value)? stepStarted,
    TResult Function(WorkflowRunEvent_StepFinished value)? stepFinished,
    TResult Function(WorkflowRunEvent_RunFinished value)? runFinished,
    TResult Function(WorkflowRunEvent_RunError value)? runError,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case WorkflowRunEvent_RunStarted() when runStarted != null:
        return runStarted(_that);
      case WorkflowRunEvent_StepStarted() when stepStarted != null:
        return stepStarted(_that);
      case WorkflowRunEvent_StepFinished() when stepFinished != null:
        return stepFinished(_that);
      case WorkflowRunEvent_RunFinished() when runFinished != null:
        return runFinished(_that);
      case WorkflowRunEvent_RunError() when runError != null:
        return runError(_that);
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
    required TResult Function(WorkflowRunEvent_RunStarted value) runStarted,
    required TResult Function(WorkflowRunEvent_StepStarted value) stepStarted,
    required TResult Function(WorkflowRunEvent_StepFinished value) stepFinished,
    required TResult Function(WorkflowRunEvent_RunFinished value) runFinished,
    required TResult Function(WorkflowRunEvent_RunError value) runError,
  }) {
    final _that = this;
    switch (_that) {
      case WorkflowRunEvent_RunStarted():
        return runStarted(_that);
      case WorkflowRunEvent_StepStarted():
        return stepStarted(_that);
      case WorkflowRunEvent_StepFinished():
        return stepFinished(_that);
      case WorkflowRunEvent_RunFinished():
        return runFinished(_that);
      case WorkflowRunEvent_RunError():
        return runError(_that);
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
    TResult? Function(WorkflowRunEvent_RunStarted value)? runStarted,
    TResult? Function(WorkflowRunEvent_StepStarted value)? stepStarted,
    TResult? Function(WorkflowRunEvent_StepFinished value)? stepFinished,
    TResult? Function(WorkflowRunEvent_RunFinished value)? runFinished,
    TResult? Function(WorkflowRunEvent_RunError value)? runError,
  }) {
    final _that = this;
    switch (_that) {
      case WorkflowRunEvent_RunStarted() when runStarted != null:
        return runStarted(_that);
      case WorkflowRunEvent_StepStarted() when stepStarted != null:
        return stepStarted(_that);
      case WorkflowRunEvent_StepFinished() when stepFinished != null:
        return stepFinished(_that);
      case WorkflowRunEvent_RunFinished() when runFinished != null:
        return runFinished(_that);
      case WorkflowRunEvent_RunError() when runError != null:
        return runError(_that);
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
    TResult Function(String runId)? runStarted,
    TResult Function(String runId, String stepId, String stepName)? stepStarted,
    TResult Function(String runId, StepRunResult result)? stepFinished,
    TResult Function(String runId, WorkflowRun run)? runFinished,
    TResult Function(String message)? runError,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case WorkflowRunEvent_RunStarted() when runStarted != null:
        return runStarted(_that.runId);
      case WorkflowRunEvent_StepStarted() when stepStarted != null:
        return stepStarted(_that.runId, _that.stepId, _that.stepName);
      case WorkflowRunEvent_StepFinished() when stepFinished != null:
        return stepFinished(_that.runId, _that.result);
      case WorkflowRunEvent_RunFinished() when runFinished != null:
        return runFinished(_that.runId, _that.run);
      case WorkflowRunEvent_RunError() when runError != null:
        return runError(_that.message);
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
    required TResult Function(String runId) runStarted,
    required TResult Function(String runId, String stepId, String stepName)
        stepStarted,
    required TResult Function(String runId, StepRunResult result) stepFinished,
    required TResult Function(String runId, WorkflowRun run) runFinished,
    required TResult Function(String message) runError,
  }) {
    final _that = this;
    switch (_that) {
      case WorkflowRunEvent_RunStarted():
        return runStarted(_that.runId);
      case WorkflowRunEvent_StepStarted():
        return stepStarted(_that.runId, _that.stepId, _that.stepName);
      case WorkflowRunEvent_StepFinished():
        return stepFinished(_that.runId, _that.result);
      case WorkflowRunEvent_RunFinished():
        return runFinished(_that.runId, _that.run);
      case WorkflowRunEvent_RunError():
        return runError(_that.message);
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
    TResult? Function(String runId)? runStarted,
    TResult? Function(String runId, String stepId, String stepName)?
        stepStarted,
    TResult? Function(String runId, StepRunResult result)? stepFinished,
    TResult? Function(String runId, WorkflowRun run)? runFinished,
    TResult? Function(String message)? runError,
  }) {
    final _that = this;
    switch (_that) {
      case WorkflowRunEvent_RunStarted() when runStarted != null:
        return runStarted(_that.runId);
      case WorkflowRunEvent_StepStarted() when stepStarted != null:
        return stepStarted(_that.runId, _that.stepId, _that.stepName);
      case WorkflowRunEvent_StepFinished() when stepFinished != null:
        return stepFinished(_that.runId, _that.result);
      case WorkflowRunEvent_RunFinished() when runFinished != null:
        return runFinished(_that.runId, _that.run);
      case WorkflowRunEvent_RunError() when runError != null:
        return runError(_that.message);
      case _:
        return null;
    }
  }
}

/// @nodoc

class WorkflowRunEvent_RunStarted extends WorkflowRunEvent {
  const WorkflowRunEvent_RunStarted({required this.runId}) : super._();

  final String runId;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorkflowRunEvent_RunStartedCopyWith<WorkflowRunEvent_RunStarted>
      get copyWith => _$WorkflowRunEvent_RunStartedCopyWithImpl<
          WorkflowRunEvent_RunStarted>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorkflowRunEvent_RunStarted &&
            (identical(other.runId, runId) || other.runId == runId));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, runId);
  }

  @override
  String toString() {
    return 'WorkflowRunEvent.runStarted(runId: $runId)';
  }
}

/// @nodoc
abstract mixin class $WorkflowRunEvent_RunStartedCopyWith<$Res>
    implements $WorkflowRunEventCopyWith<$Res> {
  factory $WorkflowRunEvent_RunStartedCopyWith(
          WorkflowRunEvent_RunStarted value,
          $Res Function(WorkflowRunEvent_RunStarted) _then) =
      _$WorkflowRunEvent_RunStartedCopyWithImpl;
  @useResult
  $Res call({String runId});
}

/// @nodoc
class _$WorkflowRunEvent_RunStartedCopyWithImpl<$Res>
    implements $WorkflowRunEvent_RunStartedCopyWith<$Res> {
  _$WorkflowRunEvent_RunStartedCopyWithImpl(this._self, this._then);

  final WorkflowRunEvent_RunStarted _self;
  final $Res Function(WorkflowRunEvent_RunStarted) _then;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? runId = null,
  }) {
    return _then(WorkflowRunEvent_RunStarted(
      runId: null == runId
          ? _self.runId
          : runId // ignore: cast_nullable_to_non_nullable
              as String,
    ));
  }
}

/// @nodoc

class WorkflowRunEvent_StepStarted extends WorkflowRunEvent {
  const WorkflowRunEvent_StepStarted(
      {required this.runId, required this.stepId, required this.stepName})
      : super._();

  final String runId;
  final String stepId;
  final String stepName;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorkflowRunEvent_StepStartedCopyWith<WorkflowRunEvent_StepStarted>
      get copyWith => _$WorkflowRunEvent_StepStartedCopyWithImpl<
          WorkflowRunEvent_StepStarted>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorkflowRunEvent_StepStarted &&
            (identical(other.runId, runId) || other.runId == runId) &&
            (identical(other.stepId, stepId) || other.stepId == stepId) &&
            (identical(other.stepName, stepName) ||
                other.stepName == stepName));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, runId, stepId, stepName);
  }

  @override
  String toString() {
    return 'WorkflowRunEvent.stepStarted(runId: $runId, stepId: $stepId, stepName: $stepName)';
  }
}

/// @nodoc
abstract mixin class $WorkflowRunEvent_StepStartedCopyWith<$Res>
    implements $WorkflowRunEventCopyWith<$Res> {
  factory $WorkflowRunEvent_StepStartedCopyWith(
          WorkflowRunEvent_StepStarted value,
          $Res Function(WorkflowRunEvent_StepStarted) _then) =
      _$WorkflowRunEvent_StepStartedCopyWithImpl;
  @useResult
  $Res call({String runId, String stepId, String stepName});
}

/// @nodoc
class _$WorkflowRunEvent_StepStartedCopyWithImpl<$Res>
    implements $WorkflowRunEvent_StepStartedCopyWith<$Res> {
  _$WorkflowRunEvent_StepStartedCopyWithImpl(this._self, this._then);

  final WorkflowRunEvent_StepStarted _self;
  final $Res Function(WorkflowRunEvent_StepStarted) _then;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? runId = null,
    Object? stepId = null,
    Object? stepName = null,
  }) {
    return _then(WorkflowRunEvent_StepStarted(
      runId: null == runId
          ? _self.runId
          : runId // ignore: cast_nullable_to_non_nullable
              as String,
      stepId: null == stepId
          ? _self.stepId
          : stepId // ignore: cast_nullable_to_non_nullable
              as String,
      stepName: null == stepName
          ? _self.stepName
          : stepName // ignore: cast_nullable_to_non_nullable
              as String,
    ));
  }
}

/// @nodoc

class WorkflowRunEvent_StepFinished extends WorkflowRunEvent {
  const WorkflowRunEvent_StepFinished(
      {required this.runId, required this.result})
      : super._();

  final String runId;
  final StepRunResult result;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorkflowRunEvent_StepFinishedCopyWith<WorkflowRunEvent_StepFinished>
      get copyWith => _$WorkflowRunEvent_StepFinishedCopyWithImpl<
          WorkflowRunEvent_StepFinished>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorkflowRunEvent_StepFinished &&
            (identical(other.runId, runId) || other.runId == runId) &&
            (identical(other.result, result) || other.result == result));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, runId, result);
  }

  @override
  String toString() {
    return 'WorkflowRunEvent.stepFinished(runId: $runId, result: $result)';
  }
}

/// @nodoc
abstract mixin class $WorkflowRunEvent_StepFinishedCopyWith<$Res>
    implements $WorkflowRunEventCopyWith<$Res> {
  factory $WorkflowRunEvent_StepFinishedCopyWith(
          WorkflowRunEvent_StepFinished value,
          $Res Function(WorkflowRunEvent_StepFinished) _then) =
      _$WorkflowRunEvent_StepFinishedCopyWithImpl;
  @useResult
  $Res call({String runId, StepRunResult result});
}

/// @nodoc
class _$WorkflowRunEvent_StepFinishedCopyWithImpl<$Res>
    implements $WorkflowRunEvent_StepFinishedCopyWith<$Res> {
  _$WorkflowRunEvent_StepFinishedCopyWithImpl(this._self, this._then);

  final WorkflowRunEvent_StepFinished _self;
  final $Res Function(WorkflowRunEvent_StepFinished) _then;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? runId = null,
    Object? result = null,
  }) {
    return _then(WorkflowRunEvent_StepFinished(
      runId: null == runId
          ? _self.runId
          : runId // ignore: cast_nullable_to_non_nullable
              as String,
      result: null == result
          ? _self.result
          : result // ignore: cast_nullable_to_non_nullable
              as StepRunResult,
    ));
  }
}

/// @nodoc

class WorkflowRunEvent_RunFinished extends WorkflowRunEvent {
  const WorkflowRunEvent_RunFinished({required this.runId, required this.run})
      : super._();

  final String runId;
  final WorkflowRun run;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorkflowRunEvent_RunFinishedCopyWith<WorkflowRunEvent_RunFinished>
      get copyWith => _$WorkflowRunEvent_RunFinishedCopyWithImpl<
          WorkflowRunEvent_RunFinished>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorkflowRunEvent_RunFinished &&
            (identical(other.runId, runId) || other.runId == runId) &&
            (identical(other.run, run) || other.run == run));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, runId, run);
  }

  @override
  String toString() {
    return 'WorkflowRunEvent.runFinished(runId: $runId, run: $run)';
  }
}

/// @nodoc
abstract mixin class $WorkflowRunEvent_RunFinishedCopyWith<$Res>
    implements $WorkflowRunEventCopyWith<$Res> {
  factory $WorkflowRunEvent_RunFinishedCopyWith(
          WorkflowRunEvent_RunFinished value,
          $Res Function(WorkflowRunEvent_RunFinished) _then) =
      _$WorkflowRunEvent_RunFinishedCopyWithImpl;
  @useResult
  $Res call({String runId, WorkflowRun run});
}

/// @nodoc
class _$WorkflowRunEvent_RunFinishedCopyWithImpl<$Res>
    implements $WorkflowRunEvent_RunFinishedCopyWith<$Res> {
  _$WorkflowRunEvent_RunFinishedCopyWithImpl(this._self, this._then);

  final WorkflowRunEvent_RunFinished _self;
  final $Res Function(WorkflowRunEvent_RunFinished) _then;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? runId = null,
    Object? run = null,
  }) {
    return _then(WorkflowRunEvent_RunFinished(
      runId: null == runId
          ? _self.runId
          : runId // ignore: cast_nullable_to_non_nullable
              as String,
      run: null == run
          ? _self.run
          : run // ignore: cast_nullable_to_non_nullable
              as WorkflowRun,
    ));
  }
}

/// @nodoc

class WorkflowRunEvent_RunError extends WorkflowRunEvent {
  const WorkflowRunEvent_RunError({required this.message}) : super._();

  final String message;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorkflowRunEvent_RunErrorCopyWith<WorkflowRunEvent_RunError> get copyWith =>
      _$WorkflowRunEvent_RunErrorCopyWithImpl<WorkflowRunEvent_RunError>(
          this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorkflowRunEvent_RunError &&
            (identical(other.message, message) || other.message == message));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, message);
  }

  @override
  String toString() {
    return 'WorkflowRunEvent.runError(message: $message)';
  }
}

/// @nodoc
abstract mixin class $WorkflowRunEvent_RunErrorCopyWith<$Res>
    implements $WorkflowRunEventCopyWith<$Res> {
  factory $WorkflowRunEvent_RunErrorCopyWith(WorkflowRunEvent_RunError value,
          $Res Function(WorkflowRunEvent_RunError) _then) =
      _$WorkflowRunEvent_RunErrorCopyWithImpl;
  @useResult
  $Res call({String message});
}

/// @nodoc
class _$WorkflowRunEvent_RunErrorCopyWithImpl<$Res>
    implements $WorkflowRunEvent_RunErrorCopyWith<$Res> {
  _$WorkflowRunEvent_RunErrorCopyWithImpl(this._self, this._then);

  final WorkflowRunEvent_RunError _self;
  final $Res Function(WorkflowRunEvent_RunError) _then;

  /// Create a copy of WorkflowRunEvent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? message = null,
  }) {
    return _then(WorkflowRunEvent_RunError(
      message: null == message
          ? _self.message
          : message // ignore: cast_nullable_to_non_nullable
              as String,
    ));
  }
}

// dart format on
