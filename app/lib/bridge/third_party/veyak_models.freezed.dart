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

// dart format on
