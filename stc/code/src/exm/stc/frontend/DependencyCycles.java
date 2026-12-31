/*
 * Copyright 2013 University of Chicago and Argonne National Laboratory
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License
 */
package exm.stc.frontend;

import java.util.ArrayList;
import java.util.Collection;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import exm.stc.frontend.VariableUsageInfo.Violation;
import exm.stc.frontend.VariableUsageInfo.ViolationType;

/**
 * Dependencies between the variables assigned in one scope, used to
 * detect circular dependencies, which certainly deadlock (issue #4).
 * For example:
 * <pre>
 *   a = b;
 *   b = c;
 *   c = a;
 * </pre>
 *
 * For each assignment of a whole variable, the caller records the
 * variables that the assigned expression certainly waits for.  So
 * that every cycle found is a deadlock, the caller must only record
 * assignments that are executed whenever the scope is executed, and
 * only reads that are certainly waited for.
 */
public class DependencyCycles {

  /** A variable assigned in this scope */
  private static class Node {
    /** Variables that the assigned expression waits for */
    final Set<String> dependencies = new LinkedHashSet<String>();
    /** Location of the first assignment, for error messages */
    final String file;
    final int line;
    final int col;

    Node(String file, int line, int col) {
      this.file = file;
      this.line = line;
      this.col = col;
    }
  }

  /**
   * Assigned variables by name, in order of first assignment, so
   * that errors are reported in a stable order.  Names are unique
   * in a scope, see {@link VariableUsageInfo}.
   */
  private final Map<String, Node> nodes =
      new LinkedHashMap<String, Node>();

  /**
   * Record an assignment
   * @param context the location of the assignment
   * @param var the assigned variable
   * @param dependencies the variables that the assigned expression
   *                     certainly waits for
   */
  public void add(Context context, String var,
                  Collection<String> dependencies) {
    Node node = nodes.get(var);
    if (node == null) {
      node = new Node(context.getInputFile(), context.getLine(),
                      context.getColumn());
      nodes.put(var, node);
    }
    node.dependencies.addAll(dependencies);
  }

  /**
   * Find circular dependencies with a depth-first search: a
   * dependency on a variable that is on the current search path
   * closes a cycle.  Each cycle in the graph is found at least once.
   * This is iterative to avoid a deep Java stack with long chains of
   * assignments.
   * @return an error for each cycle found
   */
  public List<Violation> findCycles() {
    List<Violation> result = new ArrayList<Violation>();
    Set<String> done = new HashSet<String>();
    // The search path, and for each variable on it, the
    // dependencies that are not yet searched
    List<String> path = new ArrayList<String>();
    Set<String> onPath = new HashSet<String>();
    List<Iterator<String>> todo = new ArrayList<Iterator<String>>();

    for (String start: nodes.keySet()) {
      if (done.contains(start)) {
        continue;
      }
      push(start, path, onPath, todo);
      while (!path.isEmpty()) {
        int top = path.size() - 1;
        Iterator<String> it = todo.get(top);
        if (!it.hasNext()) {
          // All dependencies of this variable are searched
          String var = path.remove(top);
          todo.remove(top);
          onPath.remove(var);
          done.add(var);
          continue;
        }
        String dep = it.next();
        if (onPath.contains(dep)) {
          List<String> cycle = path.subList(path.indexOf(dep),
                                            path.size());
          result.add(cycleError(cycle));
        } else if (!done.contains(dep) && nodes.containsKey(dep)) {
          push(dep, path, onPath, todo);
        }
        // Else: searched already, or not assigned in this scope
      }
    }
    return result;
  }

  private void push(String var, List<String> path, Set<String> onPath,
                    List<Iterator<String>> todo) {
    path.add(var);
    onPath.add(var);
    todo.add(nodes.get(var).dependencies.iterator());
  }

  /**
   * @param cycle variables in order: each depends on the next, and
   *              the last depends on the first
   * @return an error at the first assignment in the cycle
   */
  private Violation cycleError(List<String> cycle) {
    StringBuilder sb = new StringBuilder();
    sb.append("Deadlock detected: circular dependency: ");
    for (int i = 0; i < cycle.size(); i++) {
      String var = cycle.get(i);
      String next = cycle.get((i + 1) % cycle.size());
      if (i > 0) {
        sb.append(", ");
      }
      if (var.equals(next)) {
        sb.append(var + " depends on itself");
      } else {
        sb.append(var + " depends on " + next);
      }
    }
    Node first = nodes.get(cycle.get(0));
    return new Violation(ViolationType.ERROR, sb.toString(),
                         first.file, first.line, first.col);
  }
}
