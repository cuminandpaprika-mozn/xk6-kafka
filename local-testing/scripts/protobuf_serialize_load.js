// Load test isolating the protobuf serialize/deserialize hot path so the
// memory profile of xk6-kafka itself is observable. No Kafka I/O is performed
// during the test phase; only Schema Registry is involved (for getSubjectName
// and createSchema in init).

import {
  SchemaRegistry,
  VALUE,
  RECORD_NAME_STRATEGY,
  SCHEMA_TYPE_PROTOBUF,
} from "k6/x/kafka";

const topic = "xk6_kafka_perf_demo";

const schemaRegistry = new SchemaRegistry({
  url: "http://localhost:8081",
});

const valueSchema = `
syntax = "proto3";
package com.example.protobuf;

import "google/protobuf/timestamp.proto";

message Person {
  string first_name = 1;
  string last_name  = 2;
  int32  age        = 3;
  google.protobuf.Timestamp created_at = 4;
}
`;

const messageName = "com.example.protobuf.Person";

const valueSubjectName = schemaRegistry.getSubjectName({
  topic: topic,
  element: VALUE,
  subjectNameStrategy: RECORD_NAME_STRATEGY,
  schema: valueSchema,
  messageName: messageName,
});

const valueSchemaObject = schemaRegistry.createSchema({
  subject: valueSubjectName,
  schema: valueSchema,
  schemaType: SCHEMA_TYPE_PROTOBUF,
  messageName: messageName,
});

export const options = {
  scenarios: {
    serialize_loop: {
      executor: "constant-arrival-rate",
      rate: 500,
      timeUnit: "1s",
      duration: "60s",
      preAllocatedVUs: 30,
      maxVUs: 100,
    },
  },
  // Discard timings detail; we care about process RSS, not k6 metrics rendering.
  discardResponseBodies: true,
};

export default function () {
  const payload = schemaRegistry.serialize({
    data: {
      firstName: "mostafa",
      lastName: "moradian",
      age: 33,
      createdAt: "2026-06-03T10:00:00Z",
    },
    schema: valueSchemaObject,
    schemaType: SCHEMA_TYPE_PROTOBUF,
  });

  const back = schemaRegistry.deserialize({
    data: payload,
    schema: valueSchemaObject,
    schemaType: SCHEMA_TYPE_PROTOBUF,
  });

  // Touch the field so the JS engine cannot dead-code the deserialize call.
  if (back.firstName !== "mostafa") {
    throw new Error("unexpected deserialize result");
  }
}
